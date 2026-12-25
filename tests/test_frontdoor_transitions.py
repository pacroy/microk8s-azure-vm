"""Verify resource actions across mocked Front Door transitions."""

import json
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class FrontDoorTransitionTest(unittest.TestCase):
    """Inspect plans, not just resource attributes, for replacement."""

    def test_removal_and_recreation_preserve_core_resources(self):
        """Check that the planned transitions keep core resources unchanged."""
        result = subprocess.run(
            [
                "terraform",
                "test",
                "-json",
                "-verbose",
                "-filter=tests/private_ingress.tftest.hcl",
            ],
            cwd=ROOT,
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(result.returncode, 0, result.stderr)

        plans = {}
        migrations = {}
        for line in result.stdout.splitlines():
            event = json.loads(line)
            if event["type"] == "test_plan":
                migrations[event["@testrun"]] = {
                    resource["address"]: resource.get("previous_address")
                    for resource in event["test_plan"]["resource_changes"]
                }
                plans[event["@testrun"]] = {
                    resource["address"]: resource["change"]["actions"]
                    for resource in event["test_plan"]["resource_changes"]
                }

        changes = plans["enable_restrictions_plan"]
        for address in ("azurerm_linux_virtual_machine.main", "azurerm_public_ip.main"):
            self.assertEqual(changes.get(address), ["no-op"], address)
        self.assertEqual(changes["azurerm_network_security_group.default"], ["update"])
        waf_policy = "azapi_resource.frontdoor_firewall_policy[0]"
        self.assertEqual(changes[waf_policy], ["update"])
        self.assertIn(
            plans["migrate_frontdoor_addresses"][waf_policy],
            (["no-op"], ["update"]),
        )
        self.assertEqual(
            migrations["migrate_frontdoor_addresses"][waf_policy],
            "azurerm_cdn_frontdoor_firewall_policy.main",
        )
        self.assertIn(plans["migrate_indexed_waf"][waf_policy], (["no-op"], ["update"]))
        self.assertEqual(
            migrations["migrate_indexed_waf"][waf_policy],
            "azurerm_cdn_frontdoor_firewall_policy.main[0]",
        )

        for run, frontdoor_action in (
            ("transition_disable_plan", "delete"),
            ("transition_reenable_plan", "create"),
        ):
            with self.subTest(run=run):
                self.assertIn(run, plans)
                plan = plans[run]
                for address in (
                    "azurerm_linux_virtual_machine.main",
                    "azurerm_public_ip.main",
                    "azurerm_private_link_service.ingress",
                ):
                    self.assertEqual(plan.get(address), ["no-op"], address)

                self.assertEqual(
                    plan.get("azurerm_cdn_frontdoor_profile.main[0]"),
                    [frontdoor_action],
                )
                self.assertEqual(
                    plan.get("azurerm_monitor_diagnostic_setting.frontdoor[0]"),
                    [frontdoor_action],
                )
                self.assertEqual(
                    plan.get("azurerm_log_analytics_workspace.frontdoor[0]"),
                    ["no-op"],
                )

        for run, diagnostic_action, workspace_action in (
            ("logging_disable_plan", "delete", "no-op"),
            ("logging_reenable_plan", "create", "no-op"),
            ("workspace_retire_plan", None, "delete"),
        ):
            with self.subTest(run=run):
                plan = plans[run]
                if diagnostic_action:
                    self.assertEqual(
                        plan.get("azurerm_monitor_diagnostic_setting.frontdoor[0]"),
                        [diagnostic_action],
                    )
                self.assertEqual(
                    plan.get("azurerm_log_analytics_workspace.frontdoor[0]"),
                    [workspace_action],
                )
                for address in (
                    "azurerm_linux_virtual_machine.main",
                    "azurerm_public_ip.main",
                    "azurerm_cdn_frontdoor_profile.main[0]",
                ):
                    self.assertEqual(plan.get(address), ["no-op"], address)


if __name__ == "__main__":
    unittest.main()
