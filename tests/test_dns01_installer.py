"""Exercise the cloud-init installer without a Kubernetes cluster."""

import base64
import os
import shutil
import subprocess
import tempfile
import textwrap
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
REPO_URL = "https://pacroy.github.io/helm-repo"
REPO_CONFIG = "/var/snap/microk8s/common/cluster-issuer-helm/repositories.yaml"
REPO_CACHE = "/var/snap/microk8s/common/cluster-issuer-helm/cache"


class InstallerTest(unittest.TestCase):
    """Verify repository initialization and fail-fast installer behavior."""

    def setUp(self):
        tmp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, tmp)
        template = (ROOT / "init.cfg.tftpl").read_text()
        script = template.split("    content: |\n", 1)[1].split("%{ endif ~}", 1)[0]
        script = textwrap.dedent(script)
        installer_path = 'PATH="/snap/bin:$PATH"'
        self.assertEqual(script.count(installer_path), 1)
        script = script.replace(installer_path, 'PATH="$MOCK_BIN:/usr/bin:/bin"')
        fields = (
            ("dns01_secret_name", "azuredns-config"),
            ("dns01_secret_key", "client-secret"),
        )
        for field, value in fields:
            encoded = base64.b64encode(value.encode()).decode()
            script = script.replace("${" + field + "}", encoded)
        self.installer = tmp / "installer"
        self.installer.write_text(script)
        mock = tmp / "microk8s"
        mock_script = """\
            #!/bin/sh
            printf '%s\\n' "$*" >> "$CALLS"
            if [ "$1" = kubectl ]; then
              printf '%s\\n' "$SECRET_KEY"
            elif [ "$1 $2 $3" = "helm3 repo add" ] && [ "$FAIL_ADD" = yes ]; then
              echo "repository unavailable" >&2
              exit 1
            elif [ "$1 $2 $3" = "helm3 repo update" ] && [ "$FAIL_UPDATE" = yes ]; then
              echo "repository update failed" >&2
              case " $* " in
                *" --fail-on-repo-update-fail "*) exit 1 ;;
              esac
            fi
        """
        mock.write_text(textwrap.dedent(mock_script))
        mock.chmod(0o755)
        self.calls = tmp / "calls"
        self.env = dict(
            os.environ,
            PATH=f"{tmp}:{os.environ['PATH']}",
            MOCK_BIN=str(tmp),
            CALLS=str(self.calls),
            SECRET_KEY="client-secret",
            FAIL_ADD="no",
            FAIL_UPDATE="no",
            HELM_REPOSITORY_CONFIG=str(tmp / "other-repositories.yaml"),
            HELM_REPOSITORY_CACHE=str(tmp / "other-cache"),
        )

    def run_installer(self):
        """Execute the installer with the stubbed MicroK8s command."""
        return subprocess.run(
            ["sh", str(self.installer)],
            env=self.env,
            capture_output=True,
            text=True,
            check=False,
        )

    def test_repeated_runs_configure_isolated_repository_before_install(self):
        """Initialize the same isolated repository before every installation."""
        for _ in range(2):
            result = self.run_installer()
            self.assertEqual(result.returncode, 0, result.stderr)
        calls = self.calls.read_text().splitlines()
        self.assertEqual(len(calls), 8)
        for offset in (0, 4):
            self.assertIn("get secret azuredns-config", calls[offset])
            self.assertIn(
                f"helm3 repo add pacroy {REPO_URL} --force-update",
                calls[offset + 1],
            )
            self.assertIn("helm3 repo update pacroy", calls[offset + 2])
            self.assertIn("--fail-on-repo-update-fail", calls[offset + 2])
            self.assertIn(
                "helm3 upgrade --install cluster-issuer pacroy/cluster-issuer",
                calls[offset + 3],
            )
            for call in calls[offset + 1 : offset + 4]:
                self.assertIn(f"--repository-config {REPO_CONFIG}", call)
                self.assertIn(f"--repository-cache {REPO_CACHE}", call)

    def test_missing_secret_key_stops_before_repository_changes(self):
        """Leave Helm untouched when the required Secret key is absent."""
        self.env["SECRET_KEY"] = "wrong-key"
        result = self.run_installer()
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(len(self.calls.read_text().splitlines()), 1)

    def test_mock_does_not_depend_on_inherited_path(self):
        """Keep all MicroK8s commands stubbed despite the caller's PATH."""
        self.env["PATH"] = "/usr/bin:/bin"
        result = self.run_installer()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(len(self.calls.read_text().splitlines()), 4)

    def test_repository_failure_stops_install(self):
        """Propagate repository registration errors without installing."""
        self.env["FAIL_ADD"] = "yes"
        result = self.run_installer()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("repository unavailable", result.stderr)
        self.assertEqual(len(self.calls.read_text().splitlines()), 2)

    def test_update_failure_stops_install(self):
        """Propagate index refresh errors without installing."""
        self.env["FAIL_UPDATE"] = "yes"
        result = self.run_installer()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("repository update failed", result.stderr)
        self.assertEqual(len(self.calls.read_text().splitlines()), 3)


if __name__ == "__main__":
    unittest.main()
