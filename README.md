# Single Node MicroK8s on Azure VM

[![Lint Code Base](https://github.com/pacroy/microk8s-azure-vm/actions/workflows/linter.yml/badge.svg?branch=main)](https://github.com/pacroy/microk8s-azure-vm/actions/workflows/linter.yml)

This [Terraform](https://www.terraform.io/) project deploys and configures a single node [MicroK8s](https://microk8s.io/) cluster on single virtual machine in Azure cloud. The cluster can run small workloads that are non-critical while minimizing cost.

## Components

The following resources will be created:

- A virtual network with one `default` subnet associated with a network security group that allow:
  - Incoming SSH (randomized VM port) and kubectl (port 16443) traffic from AzureCloud by default, or configured IPv4 ranges
  - Incoming HTTPS traffic to the NGINX ingress NodePort from the Private Link Service NAT subnet and Azure load-balancer probes
  - No other inbound traffic to the ingress NodePorts, unless the direct public web option is enabled
- A Linux virtual machine (Ubuntu 24.04 LTS) deployed in the `default` subnet.
- A public IP for the public load balancer.
- A public load balancer that will route:
  - Incoming SSH traffics from a random port (20000-24999) to VM random SSH port (10001-16442).
  - Incoming kubectl traffics from a random port (25000-29999) to VM port 16443.
  - HTTP and HTTPS traffic only while the direct public web option is enabled.
  - Outbound traffics from the VM to the Internet via the public IP
- An internal Standard Load Balancer and Private Link Service for HTTPS to the ingress NodePort.
- Azure Front Door Premium with a custom domain and WAF by default. Front Door can be disabled for direct public access; the WAF is then absent.

The Linux virtual machine will also be initialized using [cloud-init](https://cloudinit.readthedocs.io/en/latest/) configuration that perform the following:

- Update and upgrade software packages
- Change SSH port
- Install the latest Kubernetes version of MicroK8s
- Enable dns, storage, and helm3 plugin services
- Configure the cluster IP and DNS and generate KUBECONFIG file
- Use [Helm](https://helm.sh/) to install:
  - [NGINX Ingress Controller](https://docs.nginx.com/nginx-ingress-controller/) (F5 NGINX)
  - [cert-manager](https://cert-manager.io/docs/)
  - Preparation for the [Let's Encrypt](https://letsencrypt.org/) Production ACME [cluster-issuer](https://github.com/pacroy/cluster-issuer-helm) using Azure DNS-01
- Configure unattended OS upgrades
- Setup automatic weekly reboot on Sunday at 00:30 UTC

## Prerequisites

- [Terraform CLI](https://www.terraform.io/downloads)
- An active Azure subscription, create a resource group you want to deploy to
- [Azure CLI](https://docs.microsoft.com/en-us/cli/azure/install-azure-cli), [log in to Azure Cloud](https://docs.microsoft.com/en-us/cli/azure/authenticate-azure-cli) and [change to the subscription](https://docs.microsoft.com/en-us/cli/azure/manage-azure-subscriptions-azure-cli#change-the-active-subscription) you want to deploy to
- [kubectl](https://kubernetes.io/docs/tasks/tools/#kubectl)
- Clone this repository to your computer
- An application hostname in an Azure DNS zone. When using Front Door, choose an Azure region supported by [Front Door Private Link](https://learn.microsoft.com/en-us/azure/frontdoor/private-link).

**DNS-01 requires operator setup.** cert-manager is installed at bootstrap,
but the ClusterIssuer is not installed until the operator creates the Azure
DNS Secret and runs the installer below. Keep any existing public web path and
working certificate renewal until DNS-01 and the ingress certificate are
verified. Front Door Private Link requires a trusted, matching certificate.

## Usage

### A. Create Terraform Workspace

1. Go to [Terraform Cloud](https://app.terraform.io/) and create a new workspace.

2. Choose `CLI-driven workflow`.

3. Name your workspace and click `Create workspace`.

### B. Execute Apply

Before provisioning the VM, configure `dns01_azure` as described in
[Front Door and private-origin cutover](#d-front-door-and-private-origin-cutover).
Otherwise, cloud-init will not prepare the DNS-01 issuer installer.
For a new deployment without Front Door, follow
[Fresh installation with direct access](#fresh-installation-with-direct-access)
before the first apply and continue there after connecting.

There are 2 ways to execute your workspace:

- [Remote Execution](#remote-execution)
- [Local Execution](#local-execution)

#### Remote Execution

Use this method if you have [Azure service principal](https://learn.microsoft.com/en-us/azure/active-directory/develop/app-objects-and-service-principals) with client ID and secret. Otherwise, use [Local Execution](#local-execution).

1. In your Terraform workspace, go to *Variables*.

2. Add the following `Terraform variables`:

    | Variable | Description |
    | --- | --- |
    | resource_group_name | Resource group name to provision all resources. |
    | suffix | Suffix of all resource names. |
    | application_hostname | Application hostname for Front Door and the origin certificate. |
    | frontdoor_private_link_location | Optional supported Front Door Private Link region. Defaults to `southeastasia`. |
    | dns01_azure | Azure DNS identifiers and Kubernetes Secret reference for DNS-01; see the cutover instructions. |
    | enable_frontdoor | Optional; defaults to `true`. Set `false` to remove Front Door and its WAF. |
    | enable_frontdoor_logging | Optional; defaults to `true` for access and WAF logs. |
    | retain_frontdoor_log_workspace | Optional; defaults to `true` independently of Front Door. Setting `false` deletes the workspace. |
    | frontdoor_log_retention_days | Optional workspace retention in days; defaults to 30. |
    | retain_public_web | Enables direct public HTTP/HTTPS, bypassing WAF; required when Front Door is disabled. |
    | http_access_rules | Optional named IP ranges for the direct public web path. |
    | frontdoor_allowed_ip_ranges | Optional IP addresses/CIDRs allowed through the Front Door WAF; empty disables the IP rule. |
    | frontdoor_allow_application_insights_availability | Opt in to exempting Application Insights availability test service IPs from the WAF IP block rule. |
    | control_access_ip_ranges | SSH and Kubernetes API sources; defaults to `["AzureCloud"]`. |

    Existing Terraform Cloud workspaces must set `application_hostname` as a
    Terraform variable before planning this configuration, including
    VCS-triggered speculative plans. Use the actual application hostname.
    Override `frontdoor_private_link_location` if another supported region is
    appropriate for your origin.

    *Note: See all variables in [variables.tf](variables.tf)*

3. Add the following `Environment variables`:

    | Variable            | Description                                                                                     |
    | ------------------- | ----------------------------------------------------------------------------------------------- |
    | ARM_CLIENT_ID       | Azure AD application ID of  the service principal that have permissions to provision resources. |
    | ARM_CLIENT_SECRET   | Azure AD application secret. Don't forget to mark `Sensitive`.                                  |
    | ARM_SUBSCRIPTION_ID | Azure subscription ID.                                                                          |
    | ARM_TENANT_ID       | Azure tenant ID.                                                                                |

4. In your terminal, log in Terraform cloud.

    ```sh
    terraform login
    ```

5. Configure the following environment variables:

    ```sh
    export TF_CLOUD_ORGANIZATION="your_terraform_cloud_org"
    export TF_WORKSPACE="your_workspace_name"
    ```

6. Initialize.

    ```sh
    terraform init
    ```

7. Apply.

    ```sh
    terraform apply
    ```

#### Local Execution

Use this method if you use your personal credential to log in Azure.

1. In your Terraform workspace, go to *Settings* -> *General* and change *Execution Mode* to `Local`.
2. In your terminal, log in to Azure using `az login` command.
3. Make sure you switch to the right subscription.

    ```sh
    az account set --subscription "your_subscription_name"
    ```

4. Log in Terraform cloud.

    ```sh
    terraform login
    ```

5. Configure the following environment variables:

    ```sh
    export TF_CLOUD_ORGANIZATION="your_terraform_cloud_org"
    export TF_WORKSPACE="your_workspace_name"
    ```

6. Initialize.

    ```sh
    terraform init
    ```

7. Apply.

    ```sh
    terraform apply -var resource_group_name="your_resource_group" -var suffix="your_instance_suffix" -var application_hostname="bookstack.example.com"
    ```

    To use a different supported region, add
    `-var frontdoor_private_link_location="eastus"`.

    For an existing deployment, set `retain_public_web=true` on the first apply
    to preserve the legacy path while preparing the private origin. To restrict
    that direct path to specific IP ranges:

    ```sh
    terraform apply -var resource_group_name="your_resource_group" -var suffix="your_instance_suffix" -var application_hostname="bookstack.example.com" -var retain_public_web=true -var 'http_access_rules=[{name="AllowOffice",source_ip_ranges=["192.0.2.0/24","198.51.100.0/24"]},{name="AllowPartner",source_ip_ranges=["203.0.113.0/24"]}]'
    ```

    `source_ip_ranges` accepts IP addresses or CIDR ranges. A single entry can also be an Azure service tag. Rules are assigned priorities 200, 210, and so on in list order. If `retain_public_web` is true and no rules are set, HTTP and HTTPS are accessible from the Internet without WAF inspection.

### C. Configure and Connect

Run SSH, SCP, and kubectl from a host in AzureCloud by default; other Internet sources cannot access the control ports. See [IP access restrictions](#ip-access-restrictions) to configure different sources.

1. Once apply completed, create SSH key file as you need this to SSH into the VM.

    ```sh
    terraform output -raw private_key > id_rsa
    chmod 600 id_rsa
    ```

2. SSH into the VM. Note: You might need to wait a bit before you can connect.

    ```sh
    SSH_PORT="$(terraform output ssh_port)"
    VM_FQDN="$(terraform output -json public_ip | jq -r ".fqdn")"
    echo "SSH_PORT: $SSH_PORT"
    echo "VM_FQDN : $VM_FQDN"
    ssh -i id_rsa -l azureuser -p $SSH_PORT $VM_FQDN
    ```

    Enter `yes` to confirm to connect.

3. In SSH session, follow cloud-init logs.

    ```sh
    tail +1f /var/log/cloud-init-output.log
    ```

    Wait until it finishes and you see the final `Cloud-init v. ... finished at ... Datasource DataSourceAzure ...` line in the output.

    Press <kbd>Ctrl + C</kbd> to exit from the log. Then press <kbd>Ctrl + D</kbd> to quit the SSH session.

4. Download KUBECONFIG file.

    ```sh
    scp -i id_rsa -P $(terraform output ssh_port) azureuser@$(terraform output -json public_ip | jq -r ".fqdn"):admin.config admin.config
    ```

5. Note the FQDN and port of your VM.

    ```sh
    echo "server: https://$(terraform output -json public_ip | jq -r ".fqdn"):$(terraform output kubectl_port)"
    ```

6. Edit the `admin.config` file that you download in 7 and update the field `clusters.cluster.server` with the hostname and port you note in 8.

    ```yaml
    apiVersion: v1
    clusters:
    - cluster:
        certificate-authority-data: xxx==
        server: https://xxxxxxx.southeastasia.cloudapp.azure.com:2xxxx
    ```

7. Test kubectl connection.

    ```sh
    export KUBECONFIG=admin.config
    kubectl get nodes
    ```

    You should see the only node of your MicroK8s cluster and it is now ready for your use.

8. Complete the certificate cutover and the selected traffic setup below. Point
   the application hostname at the public IP only when intentionally using the
   direct public web mode described in section E.

### D. Front Door and private-origin cutover

The Front Door route and private origin are provisioned in stages. Set
`application_hostname` to the real, public application FQDN before planning;
it has no default. `frontdoor_private_link_location` is optional and defaults
to `southeastasia`. In Terraform Cloud, set `dns01_azure` as a Terraform
variable with HCL enabled. The `ARM_*` environment variables authenticate
Terraform to provision Azure infrastructure; the DNS-01 identity below is for
cert-manager and should be a separate, least-privilege service principal:

```hcl
application_hostname = "wiki.example.com"
frontdoor_health_probe_path = "/status"

dns01_azure = {
  subscription_id     = "00000000-0000-0000-0000-000000000001"
  tenant_id           = "00000000-0000-0000-0000-000000000002"
  client_id           = "00000000-0000-0000-0000-000000000003"
  resource_group_name = "dns-resource-group"
  hosted_zone_name    = "example.com"
  secret_name         = "azuredns-config"
  secret_key          = "client-secret"
  # Optional: environment = "AzurePublicCloud"
}
```

This is a local `.tfvars` example. In Terraform Cloud, set
`application_hostname` and `frontdoor_health_probe_path` as separate scalar
Terraform variables. For `dns01_azure`, paste only the object expression (the
contents beginning with `{`, without `dns01_azure =`) into its HCL-enabled
Terraform variable.

Replace the examples with the deployment's actual values. The DNS zone must
be public, authoritative for the application hostname, and hosted in Azure
DNS. Grant the DNS-01 service principal DNS Zone Contributor on that zone, or
equivalent least-privilege record permissions. Its client secret is supplied
later through a Kubernetes Secret, not a Terraform variable. Terraform state
and cloud-init contain the identity identifiers and Secret name/key only.
Set `dns01_azure` before creating the VM so cloud-init prepares the installer
and its non-secret values. Optionally set `environment` for a non-default
Azure cloud. Set `email` to an address monitored for ACME notifications. With
`dns01_azure` unset, no ClusterIssuer is installed or installer prepared.

BookStack and its database are application workloads; this Terraform project
does not install them. The
[pacroy/bookstack-helm required-Secrets instructions](https://github.com/pacroy/bookstack-helm#required-secrets)
describe the existing Secrets and keys: `bookstack-app` with `app-key`, and
`bookstack-db` with `password` and `root-password`, created in the release
namespace before installing. Keep the application key stable for existing
encrypted data. Follow the chart's [install values](https://github.com/pacroy/bookstack-helm#install)
and [configuration reference](https://github.com/pacroy/bookstack-helm#configuration);
set `appHost` to `application_hostname`, and for DNS-01 use
`ingress.clusterIssuer: letsencrypt-prod` and
`ingress.http01EditInPlace: false`. Never put Secret contents in Helm values.
These BookStack Secrets are separate from the `azuredns-config` Secret.

Before cutover, inspect public CAA policy for the application hostname, its
parent zone, and the target if the hostname is a CNAME. Front Door managed
TLS needs DigiCert, while the origin certificate needs Let's Encrypt. Where
CAA restricts issuance, the effective policy must authorize both
`0 issue "digicert.com"` and `0 issue "letsencrypt.org"`; preserve any other
issuers you rely on. A CAA record at a name overrides the inherited parent
policy. A CNAME owner cannot also have a CAA record set. For a hostname that
already has a same-name CAA record, such as `wiki-test`, use an Azure DNS A
alias to the Front Door endpoint instead of replacing that record with a
CNAME. Microsoft Learn separately documents A/AAAA/CNAME alias record sets,
Front Door endpoints as supported targets, and an A alias at a non-apex name.
Together, these support an Azure DNS A alias at a subdomain targeting a Front
Door endpoint. An A alias is not a CNAME, so the CAA record set can remain at
the same name. See [Azure DNS alias records](https://learn.microsoft.com/en-us/azure/dns/dns-alias)
and the [non-apex A-alias tutorial](https://learn.microsoft.com/en-us/azure/dns/tutorial-alias-rr).
If the DNS zone and Front Door endpoint are in different subscriptions,
register the `Microsoft.Network` resource provider in both subscriptions and
ensure the operator can manage the zone and select the target endpoint. The
cited documentation does not establish cross-tenant support.

If you cannot use an A alias, a subdomain CNAME requires removing or moving
the same-name CAA record. Before changing it, assess the CAA policy inherited
from the parent and any policy followed at the CNAME target; changing a parent
record can affect other names below it. Do not remove or relax CAA without
ensuring the effective policy still authorizes every required issuer. At an
apex, Azure DNS alias A records also coexist with a separate CAA record set.
If no CAA policy applies, no CAA record is required. Verify public DNS after
changes and wait out the published TTL before retrying certificate
provisioning or changing application traffic.

1. Configure Terraform with `frontdoor_route_enabled=false`,
   `frontdoor_health_probe_path="/status"` for BookStack, and
   `waf_mode="Detection"`, then apply. The initial WAF policy uses Microsoft
   Default Rule Set 2.1. Front Door access and WAF logs are enabled by default;
   review [logging and WAF evaluation](#front-door-logging-and-waf-evaluation)
   before testing. For an existing deployment, set `retain_public_web=true` on the
   first apply only if needed to preserve its old public web path during
   migration. That direct path bypasses WAF; constrain it with
   `http_access_rules`. If enabled with no rules, HTTP and HTTPS are open to
   the Internet without WAF inspection.
2. Approve the pending Front Door private endpoint connection in the Private
   Link Service shown by `terraform output -raw private_link_service_id`.
   Reserve the dedicated Private Link NAT subnet for this service; do not
   place other workloads in it.
3. Use `terraform output -raw frontdoor_domain_validation_token` as the value
   of Front Door's domain-validation TXT record. For
   `wiki.example.com`, the record name is `_dnsauth.wiki.example.com`; for an
   apex domain, Azure DNS uses the label `_dnsauth` at the zone root. This
   ownership record is separate from both the application traffic record and
   cert-manager's `_acme-challenge` records. Wait until Front Door reports
   domain validation complete.
4. After cert-manager is installed, create the Azure DNS Secret in
   cert-manager's cluster-resource namespace (`cert-manager` by default),
   using a protected file containing only the DNS-01 service principal's
   client secret:

   ```sh
   kubectl -n cert-manager create secret generic azuredns-config \
     --from-file=client-secret=/secure/path/to/client-secret
   ```

   Replace the example Secret name and key to match `dns01_azure`. Do not put
   the credential in Terraform variables, state, cloud-init, shell arguments,
   or Helm values. Restrict access to the source file and Kubernetes Secret.
5. On the VM, run `sudo /usr/local/sbin/install-dns01-issuer`. The installer
   checks the Secret and key, configures and updates the official chart
   repository in a dedicated Helm configuration, then installs or upgrades
   cluster-issuer chart `2.2.0` using prepared non-secret values. It switches
   an existing Helm release to DNS-01 with reset values; verify renewal before
   removing the old path. Wait for
   `kubectl wait --for=condition=Ready clusterissuer/letsencrypt-prod --timeout=120s`.
6. Deploy or update BookStack only after the ClusterIssuer is Ready. Create
   the chart's required application and database Secrets and apply its values
   as described in the linked [Secret](https://github.com/pacroy/bookstack-helm#required-secrets)
   and [install](https://github.com/pacroy/bookstack-helm#install) instructions.
   Set `appHost` to `application_hostname`, use
   `ingress.clusterIssuer: letsencrypt-prod`, and set
   `ingress.http01EditInPlace: false` for DNS-01. Wait for the ingress
   certificate to become Ready, confirm it covers `application_hostname` and
   is trusted, and verify BookStack is healthy. BookStack's unauthenticated
   `/status` endpoint returns HTTP 200 when its database, cache, and session
   checks pass; a failed check returns HTTP 500. See the [BookStack status route](https://github.com/BookStackApp/BookStack/blob/release/routes/web.php).
7. Set `frontdoor_route_enabled=true` and apply only after the origin
   certificate and application are ready. Wait for the Front Door managed
   certificate, private endpoint approval, and healthy origin. Front Door
   connects to the origin over HTTPS, validates its certificate name, and
   sends `application_hostname` as the Host header. Its health probe is an
   HTTPS GET; `/status` is a suitable BookStack path.
8. Before changing public DNS, test the Front Door endpoint while preserving
   the application hostname for TLS and the HTTP Host header:

   ```sh
   APP_HOSTNAME="wiki.example.com"
   FRONTDOOR_HOSTNAME="$(terraform output -raw frontdoor_hostname)"
   curl --fail --show-error --silent \
     --connect-to "${APP_HOSTNAME}:443:${FRONTDOOR_HOSTNAME}:443" \
     "https://${APP_HOSTNAME}/status"
   curl --head --show-error \
     --connect-to "${APP_HOSTNAME}:80:${FRONTDOOR_HOSTNAME}:80" \
     "http://${APP_HOSTNAME}/"
   ```

   Replace the example hostname. Confirm the first request returns healthy
   status with a valid HTTPS certificate and the second redirects to HTTPS.
   Also exercise BookStack login and expected application traffic.
9. Change the application traffic record to Front Door. For a subdomain
   without same-name CAA, use a CNAME to
   `terraform output -raw frontdoor_hostname`. If same-name CAA must remain and
   Azure DNS hosts the zone, use the non-apex A-alias option described above.
   For an apex hostname in Azure DNS, use an alias A record targeting the
   Front Door endpoint. Do not pin a Front Door IP address. Microsoft also
   documents [Front Door apex-domain setup](https://learn.microsoft.com/en-us/azure/frontdoor/apex-domain).
   These are documented DNS options, not a verification of this deployment's
   alias record or cutover.
   Keep the `_dnsauth` validation record and `_acme-challenge` records
   separate. Check public DNS from outside the VM and allow for the old record
   TTL to expire. Re-test HTTPS, redirect, `/status`, login, and expected app
   traffic through the public name.
10. Once Front Door is serving the application, set `retain_public_web=false`
    and apply. From a network not covered by any temporary allow rule, verify
    direct requests to the VM's public IP on ports 80 and 443 fail; also verify
    SSH, kubectl, and VM outbound access still work. Review WAF diagnostic
    logs and tune false positives while `waf_mode="Detection"`; Detection logs
    matches but does not block them. Switch to `waf_mode="Prevention"` only
    after this review, apply, and repeat the application checks.

The operator manages the application traffic and Front Door validation
records; cert-manager manages `_acme-challenge` TXT records outside Terraform.
For rollback, keep the old DNS target and its TTL information until cutover is
verified. If needed, restore the previous traffic record. Re-enabling
`retain_public_web` restores a direct public path that bypasses WAF; restrict
it with `http_access_rules` (an empty list allows all Internet sources) and
disable it again as soon as the rollback is complete.

#### Front Door logging and WAF evaluation

Terraform creates a dedicated Log Analytics workspace in the existing resource
group, even in direct-access mode, independently of the Front Door profile.
The default `PerGB2018` pay-as-you-go workspace has 30-day retention; set
`frontdoor_log_retention_days` to a whole number from 30 to 730 to change it.
With `enable_frontdoor=true` and `enable_frontdoor_logging=true` (the defaults),
the profile diagnostic setting sends only `FrontDoorAccessLog` and
`FrontDoorWebApplicationFirewallLog` to `AzureDiagnostics`. No health-probe
logs, metric exports, extra destinations, sampling, daily cap, or long-term
retention are configured. The workspace ID and name are available as
`frontdoor_log_workspace_id` and `frontdoor_log_workspace_name` outputs.
Ensure the Terraform identity can create the workspace and diagnostic setting.

**Cost and privacy:** Front Door log export, Log Analytics ingestion and
extended retention can incur charges; query, search and other Azure Monitor
features can also have charges. Actual charges depend on volume, region,
subscription and pricing; no fixed free allowance or exact bill is guaranteed.
Azure includes 31 days of Analytics retention in ingestion pricing, so reducing
retention below 31 days does not reduce that cost. A 30-day setting can retain
data for 31 days; see [retention](https://learn.microsoft.com/en-us/azure/azure-monitor/logs/data-retention-configure)
for strict 30-day deletion. Choose retention for operational and legal needs.
The [Front Door resource log reference](https://learn.microsoft.com/en-us/azure/frontdoor/monitor-front-door-reference#resource-logs)
lists these categories as `AzureDiagnostics` and does not support the Basic
log plan; this configuration uses Analytics, not Basic or Auxiliary.
Inspect workspace **Usage and estimated costs** and Azure Cost Management for
actual usage and charges, and configure budget alerts separately if desired.
An optional [daily cap](https://learn.microsoft.com/en-us/azure/azure-monitor/logs/daily-cap)
can stop collection until reset, creating security-monitoring blind spots;
none is set by default.

Logs can contain client IP addresses, complete request URLs and WAF match
details in plaintext. Avoid credentials or sensitive data in URLs and test
requests; limit workspace and log access using Azure RBAC, and handle exports,
retention and access according to your privacy policy. Resource-context
permissions can also grant access to related logs; review both resource and
workspace roles. The Terraform state can contain workspace shared keys, so
protect access to it as well.

Once the route, domain, certificate and origin are ready, send an unauthenticated
request to a safe public path. Replace the example hostname with
`application_hostname`. This reaches Front Door even before the DNS cutover
while preserving the application hostname for TLS and the HTTP Host header:

```sh
APP_HOSTNAME="wiki.example.com"
FRONTDOOR_HOSTNAME="$(terraform output -raw frontdoor_hostname)"
curl -sS -D - -o /dev/null \
  --connect-to "${APP_HOSTNAME}:443:${FRONTDOOR_HOSTNAME}:443" \
  "https://${APP_HOSTNAME}/status"
```

Do not send credentials or secrets. Note the
`X-Azure-Ref` response header. In the workspace's **Logs** page, run the
following queries after allowing for ingestion delay. The table appears only
after data arrives; an ordinary request need not trigger a WAF event. For a
WAF event, use an approved, non-sensitive test request known to match a rule
in your policy; do not assume one request proves all rules work.

```kusto
AzureDiagnostics
| where TimeGenerated > ago(24h)
| where ResourceProvider == "MICROSOFT.CDN"
| where Category == "FrontDoorAccessLog"
| project TimeGenerated, requestUri_s = column_ifexists("requestUri_s", ""), httpStatusCode_s = column_ifexists("httpStatusCode_s", ""), trackingReference_s = column_ifexists("trackingReference_s", "")
| order by TimeGenerated desc
```

```kusto
AzureDiagnostics
| where TimeGenerated > ago(24h)
| where ResourceProvider == "MICROSOFT.CDN"
| where Category == "FrontDoorWebApplicationFirewallLog"
| project TimeGenerated, policyMode_s = column_ifexists("policyMode_s", ""), action_s = column_ifexists("action_s", ""), ruleName_s = column_ifexists("ruleName_s", ""), requestUri_s = column_ifexists("requestUri_s", ""), trackingReference_s = column_ifexists("trackingReference_s", "")
| order by TimeGenerated desc
```

To correlate a request, add
`| where trackingReference_s == "YOUR_X_AZURE_REF"` after `project` in
either query; compare both categories using the same reference. Rule names
include the rule set and rule ID. For details, inspect an individual WAF
record in the portal. Column availability varies as the table is populated;
if a column is missing, inspect the raw records, including `AdditionalFields`.
Scope queries to the relevant profile when the workspace contains other data.
See Microsoft's [WAF log schema and actions](https://learn.microsoft.com/en-us/azure/web-application-firewall/afds/waf-front-door-monitor).

Review rule names, actions, policy mode and correlated legitimate requests,
especially matches from representative application workflows. Detection mode
logs matches **without blocking**: do not interpret a Detection-mode `Block`
action as an actual blocked request. `AnomalyScoring`/`logandscore` is a
contribution to a score, not by itself a final block; multiple entries can
refer to one request. In Prevention, inspect the final actions and policy mode
to identify actual blocks. Investigate false positives and tune rules or
exclusions before changing `waf_mode` to `Prevention`, then verify application
behavior and actual WAF actions again.

**Lifecycle:** Set `enable_frontdoor_logging=false` to stop new collection;
the workspace and existing data remain. Setting `enable_frontdoor=false` also
removes the diagnostic setting, but retains the workspace and data. Re-enable
Front Door and logging to reattach diagnostics to the new profile and resume
collection; the disabled interval has no collected events. Retained data
expires according to retention and may continue to incur charges.

To deliberately retire the workspace and its data, first disable logging
(or Front Door), then set `retain_frontdoor_log_workspace=false`. Review the
plan for the workspace deletion and any unrelated changes before applying.
On a fresh direct-only deployment, this setting also avoids creating the
workspace. The AzureRM provider's default is soft deletion: Azure normally
allows recovery for 14 days, after which data is permanently lost; see
[workspace deletion and recovery](https://learn.microsoft.com/en-us/azure/azure-monitor/logs/delete-workspace).
Do not rely on recovery as a backup. Re-enabling management may recover a
soft-deleted workspace or create an empty one depending on Azure state.
A full `terraform destroy`, replacing the workspace due to a name, location or
resource-group change, or deleting its resource group can also delete the
workspace and eventually its data. Review every plan and preserve/export data
before any such operation.

### IP access restrictions

The following optional Terraform variables configure separate paths:

```hcl
frontdoor_allowed_ip_ranges                       = ["192.0.2.0/24", "2001:db8::/32"]
frontdoor_allow_application_insights_availability = true
control_access_ip_ranges                          = ["192.0.2.0/24", "198.51.100.10"]
```

Replace these examples with your actual client networks. An empty
`frontdoor_allowed_ip_ranges` (the default) adds no IP rule. Otherwise, a
single WAF custom rule blocks requests whose **socket source IP** is outside
the combined list. It accepts up to 600 non-overlapping IPv4/IPv6 addresses
or CIDRs, not IPv4-mapped IPv6 addresses or service tags. A client behind a
proxy is identified by the proxy's source IP, not an `X-Forwarded-For` header.
Allowed requests continue through managed WAF rules. The optional
`frontdoor_allow_application_insights_availability` defaults to `false`.
When enabled, the IP block rule matches only if the socket IP is outside both
the configured ranges **and** the `ApplicationInsightsAvailability` service
tag. It has no effect when the IP list is empty or Front Door is disabled.
The tag counts as one match value, leaving a maximum of 599 IP entries.
This is not a WAF Allow rule: requests exempted from this block still undergo
managed rule evaluation.

The tag covers availability tests across Azure customers, not just yours; it
is **not authentication**. Protect sensitive endpoints independently. Review
[Front Door service tag matching](https://learn.microsoft.com/en-us/azure/web-application-firewall/afds/service-tag-match-condition)
and [availability test access](https://learn.microsoft.com/en-us/azure/azure-monitor/app/availability).
Actual tag acceptance and traffic behavior for this configuration have not
been verified against a live Azure WAF; test your own availability locations
and permitted and denied clients, and inspect WAF logs after propagation.

The policy's default `waf_mode="Detection"` **only logs** matches, including
this IP rule; it does not restrict traffic. Blocking requires
`waf_mode="Prevention"` and an enabled Front Door route and WAF association.
Prevention also enables blocking by the managed rules. Review logs and tune
false positives before switching modes. Verify both allowed and denied clients
after propagation. If Front Door is disabled, this list has no effect.
The direct public path, if enabled, bypasses WAF entirely; restrict it separately
with `http_access_rules` or disable `retain_public_web`.

#### WAF provider transition

The existing WAF is now managed by AzAPI using the
`Microsoft.Network/frontDoorWebApplicationFirewallPolicies@2025-11-01` API:
AzureRM 4.80 does not expose `ServiceTagMatch`. This changes Terraform state
ownership even with the new option disabled. The `moved` blocks target the same
policy ID for both older unindexed and current indexed state; they are not a
guarantee that Azure will accept the migration or preserve every remote setting.
AzAPI 2.14 is required; versions 2.8 through 2.11 have a
[state-move regression](https://github.com/Azure/terraform-provider-azapi/issues/1173).
The migration has been tested with mocked providers, not an actual Azure WAF
or a real-state refresh. A synthetic-state probe with the real provider
required an Azure read even with `-refresh=false`, so it could not verify the
result offline. Back up state securely and inspect a refreshed
`terraform plan` before applying. Stop if it shows WAF or security-policy
replacement, an unexpected WAF update, a changed association, or changes to
managed rules, settings, or other resources. Out-of-band WAF settings can be
overwritten: compare the full live policy with the plan. First migrate with
the option disabled and separately enable it only after confirming the policy
and association remain intact. Follow your normal change approval and rollback
procedures; reverting this code also requires a planned state migration.

No additional WAF is intended, but Front Door, WAF requests, availability
standard tests, and Log Analytics ingestion/retention can incur charges.
Consult current Azure pricing before deployment.

`control_access_ip_ranges` defaults to `["AzureCloud"]`, preserving the existing
NSG behavior, including Azure's default virtual-network and load-balancer
allowances. To restrict control access instead, provide a non-empty list of
IPv4 addresses/CIDRs. The NSG has a 6000-source-prefix budget; this configuration
conservatively counts each address, CIDR, service tag, and wildcard entry.
Reserve five entries for the other rules with custom control access, plus one
for default public web access or one per configured HTTP source when enabled.
AzureCloud cannot be combined with addresses; the custom list replaces it.
The NSG denies other sources to the SSH VM port
and port 16443, including virtual-network sources, while retaining the Azure
load balancer's SSH health probe. The public load balancer's randomized SSH
and kubectl ports still forward to those VM ports. This is independent of
Front Door and HTTP rules.

Before changing control access, include the public IPv4 of your management
host or VPN and any required internal clients. Review the plan, keep an
existing session or another Azure recovery method available, and verify SSH
and kubectl from the intended network before disconnecting. Test a disallowed
source too. Reverting to `["AzureCloud"]` restores the default NSG behavior.
Review every deployment plan for unexpected VM, disk, public IP, or other
resource replacement before applying.

### E. Use direct public access without Front Door

`enable_frontdoor` defaults to `true`, preserving the existing Front Door
configuration. Set it to `false` only with `retain_public_web=true`; Terraform
rejects disabling both paths. Disabling Front Door destroys its profile,
endpoint, origin, custom domain, route, WAF policy and associations.
`frontdoor_hostname` and `frontdoor_domain_validation_token` are unavailable
in this mode. `frontdoor_route_enabled` has no effect while Front Door is
disabled; set it to `false` before recreating Front Door to stage validation.

**Security:** Direct HTTP/HTTPS goes to the public load balancer and bypasses
Front Door and its WAF. `http_access_rules` restricts which source IPs can
connect; an empty list permits the Internet on both ports. Include all
intended client networks, not only `AzureFrontDoor.Backend`, and use the
smallest feasible CIDR ranges. Review the ingress controller's HTTPS redirect,
application authentication, trusted proxy settings, and logging: Front Door's
redirect, TLS certificate, WAF and diagnostics no longer protect this path.
Existing `http_access_rules` apply only when `retain_public_web=true`.

The private load balancer, Private Link Service, NAT subnet, public load
balancer, public IP, VM, disks and cluster are **not** removed by this option.
They can still incur charges, as can retained diagnostic resources and
traffic. Disabling Front Door removes its managed resources, not every
Front Door-related or infrastructure charge; consult Azure pricing for the
actual resources and usage.

#### Fresh installation with direct access

1. Before the first apply, set `application_hostname` to the public
   application FQDN and configure `dns01_azure` and `email` as described at
   the start of [section D](#d-front-door-and-private-origin-cutover). Grant
   the DNS-01 identity access to the authoritative public Azure DNS zone.
   The identity's secret is supplied later as a Kubernetes Secret, not a
   Terraform variable. Ensure effective CAA policy permits Let's Encrypt.
2. Set `enable_frontdoor=false` and `retain_public_web=true`. Configure
   `http_access_rules` for all intended clients; an empty list exposes HTTP
   and HTTPS to the Internet without WAF. For Terraform Cloud, set these as
   Terraform variables and enter `http_access_rules` as HCL. For local
   execution, include them in your `.tfvars` file or `terraform apply`
   arguments, along with the required variables from section B:

   ```hcl
   enable_frontdoor  = false
   retain_public_web = true
   http_access_rules = [
     { name = "Office", source_ip_ranges = ["192.0.2.0/24"] }
   ]
   ```

   Replace the example range with your clients' networks. Review the plan,
   apply, and complete [Configure and Connect](#c-configure-and-connect).
3. Create the Azure DNS Secret and install the DNS-01 ClusterIssuer using
   steps 4 and 5 of [section D](#d-front-door-and-private-origin-cutover).
   Deploy BookStack and its required Secrets using step 6 there, and wait for
   the ingress certificate to be Ready, trusted, and valid for the hostname.
   These steps do not require Front Door domain validation or Private Link
   approval. Preserve DNS-01 access for certificate renewal.
4. Publish the application hostname as an Azure DNS A alias to the public IP
   resource, or as an A record containing its static IP. Obtain the address
   with `terraform output -json public_ip | jq -r '.ip_address'`. Preserve
   any applicable CAA policy and remove a conflicting CNAME first. A regular
   A record must be updated if the public IP changes. Verify external DNS,
   HTTPS, HTTP-to-HTTPS redirect, `/status`, login and expected application
   traffic from allowed clients, and confirm denied clients cannot connect.

#### Switch from Front Door to direct access

1. Back up the application, database, persistent volumes and application key.
   Record the existing DNS traffic record, TTL, and Front Door settings.
   Preserve the Azure DNS credentials Secret, cert-manager, the DNS-01 issuer,
   `_acme-challenge` access and the trusted origin certificate for
   `application_hostname`; the Front Door managed edge certificate is not the
   certificate used by direct ingress. Verify issuance **and renewal** before
   removing the old path. Keep CAA authorization for Let's Encrypt; preserve
   other issuer authorizations required by your environment.
2. With `enable_frontdoor=true`, set `retain_public_web=true` and configure
   `http_access_rules` for intended clients. Review the Terraform plan and
   apply only after confirming the change does not replace the VM, OS disk,
   public IP or unrelated resources. In Terraform Cloud, set these as
   Terraform variables; `http_access_rules` is an HCL list. Confirm the direct
   path works from an allowed external network before changing DNS:

   ```sh
   APP_HOSTNAME="wiki.example.com"
   PUBLIC_IP="$(terraform output -json public_ip | jq -r '.ip_address')"
   curl --fail --show-error --silent --noproxy '*' \
     --resolve "${APP_HOSTNAME}:443:${PUBLIC_IP}" \
     "https://${APP_HOSTNAME}/status"
   curl --head --show-error --noproxy '*' \
     --resolve "${APP_HOSTNAME}:80:${PUBLIC_IP}" \
     "http://${APP_HOSTNAME}/"
   ```

   Replace the example hostname. Verify the origin certificate is trusted and
   matches it, `/status` is healthy, HTTP redirects to HTTPS, and BookStack
   login and normal traffic work. Test from another network to confirm the
   intended access restrictions. Do not remove Front Door if any check fails.
3. Change the application traffic record from Front Door to the public IP.
   In Azure DNS, an A alias can target the **public IP resource**, preserving
   a same-name CAA record; see the [public-IP alias tutorial](https://learn.microsoft.com/en-us/azure/dns/tutorial-alias-pip).
   Register `Microsoft.Network` in both subscriptions if the DNS zone and
   public IP resource are in different subscriptions. A normal A record with
   the static public IP is another option; it must be updated if that IP is
   replaced. If converting from a CNAME, remove the conflicting CNAME before
   creating the A record; a CNAME cannot coexist with an A or CAA record at
   the same name. Preserve the CAA policy and validate its effective scope.
   DNS changes can interrupt traffic during the transition.
4. Verify public DNS and HTTPS, redirect, `/status`, login and expected
   application traffic from allowed clients. Wait for the previous record's
   TTL and check external resolvers before removing Front Door; cached answers
   can still send traffic to the old endpoint. If needed, restore the saved
   Front Door traffic record while that endpoint still exists and repeat the
   checks.
5. Set `enable_frontdoor=false`, keep `retain_public_web=true`, and set
   `frontdoor_route_enabled=false`. Review the plan before applying: it should
   destroy the Front Door and WAF resources, **not** replace or destroy the VM,
   OS disk, public IP, public load balancer, Private Link Service or unrelated
   resources. Stop and investigate any unexpected replacement or destruction,
   including one caused by changed cloud-init. After applying, recheck public
   DNS, HTTPS, application traffic and allowed/denied access. The old Front
   Door DNS alias and managed certificate will no longer serve traffic.

#### Recreate Front Door

1. Keep `retain_public_web=true` and the public DNS record pointing to the
   public IP. Set `enable_frontdoor=true`, `frontdoor_route_enabled=false`,
   and `waf_mode="Detection"`. Review the plan for unexpected VM, disk, public
   IP or other unrelated changes before applying. Re-creation makes a new
   Front Door endpoint and managed certificate; do not assume the previous
   hostname, domain validation token or Private Link approval remains valid.
2. Follow [Front Door and private-origin cutover](#d-front-door-and-private-origin-cutover)
   from the Private Link approval and `_dnsauth` validation steps. Obtain the
   new `frontdoor_domain_validation_token`, update the TXT record as requested,
   and approve the new pending private endpoint connection. Confirm CAA allows
   DigiCert for the new edge certificate and Let's Encrypt for the origin.
   Keep DNS-01 renewal working and confirm the origin certificate is trusted
   and covers `application_hostname`.
3. Once the origin is healthy, enable the route, verify the managed edge
   certificate and test Front Door with `curl --connect-to` as described above.
   Change the traffic record to the **new** Front Door endpoint only after
   these checks pass. Preserve same-name CAA by using an Azure DNS A alias if
   appropriate; wait for DNS propagation and verify HTTPS, redirect, health
   and application traffic. The direct path remains a WAF bypass throughout.
4. Review the plan, set `retain_public_web=false` and apply only after the
   Front Door path is verified. Confirm ports 80 and 443 on the public IP are
   no longer directly reachable, review WAF logs in Detection mode, tune false
   positives, and switch to Prevention only after validation. If cutover
   fails while the public path remains enabled, restore its public-IP traffic
   record and recheck DNS and application access; account for cached TTLs.

### F. Existing VM and issuer recovery

Cloud-init runs at initial VM creation; existing VMs do not rerun it after a
Terraform configuration update. A change to VM cloud-init custom data can
replace the VM and disrupt workloads. Review every plan and back up data before
applying a change that proposes replacement. If an existing installer reports
that there are no Helm repositories, repair the sudo user's repository
configuration and retry:

```sh
sudo microk8s helm3 repo add pacroy https://pacroy.github.io/helm-repo --force-update
sudo /usr/local/sbin/install-dns01-issuer
```

This repairs or replaces a conflicting `pacroy` alias in that sudo user's Helm
configuration. If the installer or prepared values file is absent on an old
VM, follow the [chart's Azure DNS instructions](https://github.com/pacroy/cluster-issuer-helm/blob/v2.2.0/README.md#azure-dns-setup)
to create the Secret and upgrade the chart manually with non-secret values;
do not apply a VM replacement solely to obtain the cloud-init-generated
installer.

## Troubleshooting

### EncryptionAtHost feature is not enabled

Use this command to register EncryptionAtHost within your subscription.

```sh
az feature register --namespace Microsoft.Compute --name EncryptionAtHost
```

Use this command to check the state. Wait until it changes from `Registering` to `Registered`.

```sh
az feature show --namespace Microsoft.Compute --name EncryptionAtHost
```

Once the state becomes registered, use this command again to ensure the new settings are propagated throughout the subscription.

```sh
az provider register -n Microsoft.Compute
```

Reapply again.

### Display cloud-init Output Log

SSH into the VM and execute the command below.

```sh
tail +1f /var/log/cloud-init-output.log
```

### Display unattended-upgrades Log

SSH into the VM and execute the command below.

*NOTES: Starting from v2.1.0, the updates are performed daily by the Azure platform. You can check update history in the VM's console (Operations -> Updates -> History).*

```sh
# Display upgrade log
sudo tail -F /var/log/apt/history.log

# Display output log
sudo tail -F /var/log/apt/term.log
```

### Identify hostpath Storage Location

SSH into the VM and execute the command below then look for `Path` within `Pod Template`/`Volumes`/`pv-volume`.

```sh
sudo microk8s kubectl describe deploy/hostpath-provisioner -n kube-system
```

### Display the Microk8s status

SSH into the VM and execute the command below.

```sh
sudo microk8s status
```

### Start and Stop the Cluster

SSH into the VM and execute either command below.

```sh
sudo microk8s start
sudo microk8s stop
```

### Display Number of Upgradable Packages

SSH into the VM and execute the command below.

```sh
/usr/lib/update-notifier/apt-check --human-readable
```

## Migration Notes

### Private Link backend pool

Azure Private Link Service requires a NIC-based backend pool. This version
replaces the private ingress pool's IP-based member with an association to the
VM's network interface. For an existing or partially applied deployment,
Terraform removes the old member before adding the NIC; do not remove the
zero-count migration resource or its dependency until this migration has
completed. Expect a temporary interruption of private ingress while the pool
is empty. Review the plan before applying and confirm it removes the old
private ingress backend address and adds the NIC association. The public load
balancer's backend, including SSH, kubectl, and outbound rules, is unchanged.
Afterward verify the Private Link connection and origin health before cutover.

### NSG inbound rules

The `ip_address`, `ip_address_list`, and `allow_kubectl_from_azurecloud` inputs and `ip_address` output have been removed. Public control access defaults to AzureCloud; use `control_access_ip_ranges` to select other sources.
The ingress NodePorts now deny other inbound sources, including the default
virtual-network allowance. `http_access_rules` is used only when the direct public
`retain_public_web` migration option is enabled.

For an existing deployment, run the following `terraform destroy` command using the previous configuration, then switch to this version before running `terraform apply`. This removes the old priority-100 rule.

```sh
terraform destroy -target=azurerm_network_security_rule.allow_control -var resource_group_name="your_resource_group" -var suffix="your_instance_suffix"
terraform apply -var resource_group_name="your_resource_group" -var suffix="your_instance_suffix"
```

Control access from the old IP ranges stops when the rule is removed. The apply transfers management of the remaining rules to the NSG without separately deleting them. NSG rules are managed together; any rules added outside this configuration will be removed.

### Ingress Controller Migration (v2.4.0+)

Starting from version 2.4.0, this project migrated from the community-maintained `ingress-nginx` to the officially supported [F5 NGINX Ingress Controller](https://docs.nginx.com/nginx-ingress-controller/) (`nginx-ingress`).

**Why the migration?**

The Kubernetes SIG Network announced the retirement of `ingress-nginx` effective March 2026. After this date, `ingress-nginx` will receive:

- ❌ No new releases
- ❌ No bugfixes
- ❌ No security updates

The F5 NGINX Ingress Controller is actively maintained and recommended by NGINX/F5 as the successor.

**For existing users:**

If you have an existing deployment using `ingress-nginx`, you have two options:

1. **Deploy fresh infrastructure** - The recommended approach if possible
2. **Manual migration** - Follow these steps to migrate existing workloads:

   a. Deploy a new cluster using the updated Terraform configuration

   b. Both controllers support the same `ingressClass: nginx`, so existing Ingress resources should work without modification

   c. Update your DNS records to point to the new cluster's IP

   d. Verify all ingress resources and certificates are working correctly

   e. Decommission the old cluster

**Compatibility Notes:**

- ✅ Works with cert-manager 1.18+ and 1.19+
- ✅ Supports standard Kubernetes Ingress resources
- ✅ Uses the same `ingressClass: nginx` for backward compatibility
- ✅ Compatible with Let's Encrypt ACME HTTP-01 challenges

**References:**

- [Ingress NGINX Retirement Announcement](https://kubernetes.io/blog/2025/11/11/ingress-nginx-retirement/)
- [Migration Guide from ingress-nginx to NGINX Ingress Controller](https://docs.nginx.com/nginx-ingress-controller/install/migrate-ingress-nginx/)
- [NGINX Ingress Controller Documentation](https://docs.nginx.com/nginx-ingress-controller/)
