"""Verify that the production VM lifecycle ignores simulated external tag drift."""

import json
import re
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

RESOURCE = """
terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.80.0"
    }
  }
}

variable "vm_tags" {
  type    = map(string)
  default = {}
}

resource "azurerm_linux_virtual_machine" "main" {
  name                            = "test"
  resource_group_name             = "test"
  location                        = "eastus"
  size                            = "Standard_B2s"
  admin_username                  = "testadmin"
  admin_password                  = "Test-Password-12345!"
  disable_password_authentication = false
  network_interface_ids = [
    "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test/providers/Microsoft.Network/networkInterfaces/test"
  ]
  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Premium_LRS"
  }
  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }
  REPLACEMENT
}
"""

TEST = """
mock_provider "azurerm" {}

run "seed_original_tags" {
  command   = apply
  state_key = "vm"
  module {
    source = "./seed"
  }
  variables {
    vm_tags = { changed = "before", removed = "present" }
  }
}

run "plan_original_tags" {
  command   = plan
  state_key = "vm"
  assert {
    condition = azurerm_linux_virtual_machine.main.tags == tomap({
      changed = "before", removed = "present"
    })
    error_message = "Existing VM tags must be retained."
  }
}

run "seed_external_changes" {
  command   = apply
  state_key = "vm"
  module {
    source = "./seed"
  }
  variables {
    vm_tags = { changed = "after", added = "new" }
  }
}

run "plan_external_changes" {
  command   = plan
  state_key = "vm"
  assert {
    condition = azurerm_linux_virtual_machine.main.tags == tomap({
      changed = "after", added = "new"
    })
    error_message = "Externally added, removed and changed tags must be retained."
  }
}
"""


class VmTagDriftTest(unittest.TestCase):
    """Verify mocked VM plans preserve externally modified tags."""

    def test_external_tag_drift_is_not_reconciled(self):
        """Check that added, removed and changed tags produce no VM update."""
        source = (ROOT / "main.tf").read_text()
        vm = source.split('resource "azurerm_linux_virtual_machine" "main" {', 1)[1]
        vm = vm.split("\n}\n", 1)[0]
        lifecycle = re.search(r"  lifecycle \{\n(?:.*\n)*?  \}", vm)
        self.assertIsNotNone(lifecycle, "Linux VM lifecycle block is missing")

        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory)
            (path / "seed").mkdir()
            vm_config = RESOURCE.replace("  REPLACEMENT", lifecycle.group())
            seed_config = RESOURCE.replace("REPLACEMENT", "tags = var.vm_tags")
            (path / "main.tf").write_text(vm_config)
            (path / "seed" / "main.tf").write_text(seed_config)
            (path / "vm_tags.tftest.hcl").write_text(TEST)

            init = subprocess.run(
                [
                    "terraform",
                    "init",
                    "-backend=false",
                    "-input=false",
                    "-no-color",
                    f"-plugin-dir={ROOT / '.terraform/providers'}",
                ],
                cwd=path,
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(init.returncode, 0, init.stdout + init.stderr)
            result = subprocess.run(
                ["terraform", "test", "-json", "-verbose"],
                cwd=path,
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

            plans = {}
            for line in result.stdout.splitlines():
                event = json.loads(line)
                if event["type"] == "test_plan":
                    plans[event["@testrun"]] = next(
                        item["change"]["actions"]
                        for item in event["test_plan"]["resource_changes"]
                        if item["address"] == "azurerm_linux_virtual_machine.main"
                    )
            for run in ("plan_original_tags", "plan_external_changes"):
                self.assertEqual(plans.get(run), ["no-op"], run)


if __name__ == "__main__":
    unittest.main()
