# Single Node MicroK8s on Azure VM

[![Lint Code Base](https://github.com/pacroy/microk8s-azure-vm/actions/workflows/linter.yml/badge.svg?branch=main)](https://github.com/pacroy/microk8s-azure-vm/actions/workflows/linter.yml)

This [Terraform](https://www.terraform.io/) project deploys and configures a single node [MicroK8s](https://microk8s.io/) cluster on single virtual machine in Azure cloud. The cluster can run small workloads that are non-critical while minimizing cost.

## Components

The following resources will be created:

- A virtual network with one `default` subnet associated with a network security group that allow:
  - Incoming SSH (randomized VM port) and kubectl (port 16443) traffic from AzureCloud
  - Incoming HTTPS traffic to the NGINX ingress NodePort from the Private Link Service NAT subnet and Azure load-balancer probes
  - No other inbound traffic to the ingress NodePorts, unless the temporary migration option is enabled
- A Linux virtual machine (Ubuntu 24.04 LTS) deployed in the `default` subnet.
- A public IP for the public load balancer.
- A public load balancer that will route:
  - Incoming SSH traffics from a random port (20000-24999) to VM random SSH port (10001-16442).
  - Incoming kubectl traffics from a random port (25000-29999) to VM port 16443.
  - HTTP and HTTPS traffic only while the temporary public-web migration option is enabled.
  - Outbound traffics from the VM to the Internet via the public IP
- An internal Standard Load Balancer and Private Link Service for HTTPS to the ingress NodePort.
- Azure Front Door Premium with a custom domain and WAF. The WAF starts in Detection mode and does not block requests until switched to Prevention mode.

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
- An application hostname in an Azure DNS zone and an Azure region supported by [Front Door Private Link](https://learn.microsoft.com/en-us/azure/frontdoor/private-link).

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
    | retain_public_web | Temporary migration only; retains a direct public WAF bypass. |
    | http_access_rules | Optional named IP ranges for the temporary public web path. |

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
    that temporary path to specific IP ranges:

    ```sh
    terraform apply -var resource_group_name="your_resource_group" -var suffix="your_instance_suffix" -var application_hostname="bookstack.example.com" -var retain_public_web=true -var 'http_access_rules=[{name="AllowOffice",source_ip_ranges=["192.0.2.0/24","198.51.100.0/24"]},{name="AllowPartner",source_ip_ranges=["203.0.113.0/24"]}]'
    ```

    `source_ip_ranges` accepts IP addresses or CIDR ranges. A single entry can also be an Azure service tag. Rules are assigned priorities 200, 210, and so on in list order. If `retain_public_web` is true and no rules are set, HTTP and HTTPS are accessible from the Internet without WAF inspection.

### C. Configure and Connect

Run SSH, SCP, and kubectl from a host in AzureCloud; other Internet sources cannot access the control ports.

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

8. Complete the Front Door and certificate cutover below. Do not point the application hostname at the VM's public IP.

### D. Front Door and private-origin cutover

The WAF and private-origin infrastructure is provisioned in stages. The public
web path is disabled by default; for an existing deployment explicitly set
`retain_public_web=true` before the first apply to avoid an immediate outage.
While that option is enabled, direct requests bypass the WAF.

Set `dns01_azure` before provisioning the VM, using the Azure DNS zone and
service principal identifiers and the name and key of the Secret that you
will create later. These identifiers and the Secret reference are stored in
Terraform state and cloud-init; **never include the client secret value**:

```hcl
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

In Terraform Cloud enter the object as a Terraform variable with HCL enabled;
locally set it in a `.tfvars` file. Replace the examples with the deployment's
actual identifiers. The zone must be public and authoritative for the
application hostname. Grant the service principal DNS Zone Contributor on that
zone, or the equivalent least-privilege DNS record permissions. Set `email` to
an address monitored for ACME notifications. With
`dns01_azure` unset, no ClusterIssuer is installed or installer prepared.

Before the first apply, check public CAA records for the application hostname,
its CNAME target if applicable, and parent domains when no closer CAA record
exists. Front Door's managed certificate uses DigiCert: if CAA restricts
issuance, authorize it with `0 issue "digicert.com"`. Preserve other required
issuer authorizations, such as `0 issue "letsencrypt.org"` for the origin
certificate. A new CAA record at the hostname overrides inherited parent CAA
records, so include all needed issuers there. If no CAA records apply, no CAA
record is required. Verify changes in public DNS and allow for cached TTLs
before retrying failed Front Door custom-domain provisioning.

1. Apply with `frontdoor_route_enabled=false` and `waf_mode="Detection"`.
   Enable Azure Front Door WAF diagnostic logs to a suitable destination and
   apply appropriate retention and access controls before testing. The initial
   WAF policy uses Microsoft Default Rule Set 2.1.
2. Approve the pending Front Door private endpoint connection in the Private
   Link Service shown by `terraform output -raw private_link_service_id`.
   Reserve the dedicated Private Link NAT subnet for this service; do not
   place other workloads in it.
3. Use `terraform output -raw frontdoor_domain_validation_token` to create the
   `_dnsauth` TXT record requested by Front Door and wait for domain validation.
   This record validates ownership; it is not the application's traffic record.
4. After cert-manager is installed, securely create the referenced Secret in
   cert-manager's cluster-resource namespace (`cert-manager` by default), using
   a protected file containing only the service principal's client secret:

   ```sh
   kubectl -n cert-manager create secret generic azuredns-config \
     --from-file=client-secret=/secure/path/to/client-secret
   ```

   Replace the example Secret name and key to match `dns01_azure`. Do not put
   the credential in Terraform variables, state, cloud-init, shell arguments,
   or Helm values. Restrict access to the source file and Kubernetes Secret.
   On the VM, run `sudo /usr/local/sbin/install-dns01-issuer`. This checks the
   Secret and key, configures and updates the official chart repository in a
   dedicated Helm configuration, then installs or upgrades cluster-issuer
   chart `2.2.0` using the prepared non-secret values. It switches an existing Helm release
   to DNS-01 with reset values; verify renewal before removing the old path.
   Wait for `kubectl wait --for=condition=Ready clusterissuer/letsencrypt-prod --timeout=120s`.
   Request the ingress certificate and confirm it is Ready, matches
   `application_hostname`, and is trusted. cert-manager manages the
   `_acme-challenge` TXT records; Terraform does not manage them.
5. Set `frontdoor_route_enabled=true` and apply. Wait for the managed edge
   certificate, private endpoint approval, and origin health. The origin uses
   HTTPS, certificate-name validation, and the application hostname as its Host
   header. Configure `frontdoor_health_probe_path` to an unauthenticated path
   returning HTTP 200 on an HTTPS GET.
6. Point the application DNS CNAME, or an appropriate apex alias, to
   `terraform output -raw frontdoor_hostname`. This traffic record is separate
   from the `_dnsauth` and `_acme-challenge` TXT records. Verify HTTPS and the
   HTTP-to-HTTPS redirect through Front Door, then set `retain_public_web=false`
   and apply. Verify direct requests to the public IP on ports 80 and 443 fail,
   while SSH, kubectl, and VM outbound access still work.
7. Exercise expected BookStack traffic, review the WAF diagnostic logs, and
   tune false positives in the Terraform-managed policy. Detection mode only
   logs matches; it does not block them. After validation, set
   `waf_mode="Prevention"` and apply, then repeat the application checks.

The operator manages the application and Front Door validation records;
cert-manager manages the DNS-01 challenge records outside Terraform. For
rollback, retain the previous DNS target and configuration, understand that
re-enabling `retain_public_web` restores the WAF bypass, and review the plan
before applying. Changing VM cloud-init
custom data can replace the VM and disrupt workloads; review every plan and
back up data before any migration. Existing VMs do not rerun cloud-init after a
configuration update. For an existing installer that reports no Helm
repositories, run the following on the VM before retrying the installer:

```sh
sudo microk8s helm3 repo add pacroy https://pacroy.github.io/helm-repo --force-update
sudo /usr/local/sbin/install-dns01-issuer
```

This replaces a conflicting `pacroy` alias in that sudo user's Helm
configuration. To avoid replacing an existing VM, follow the
[chart's Azure DNS instructions](https://github.com/pacroy/cluster-issuer-helm/blob/v2.2.0/README.md#azure-dns-setup)
to create the Secret and upgrade the chart manually with non-secret values;
do not assume the installer or values file exists on an old VM.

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

The `ip_address`, `ip_address_list`, and `allow_kubectl_from_azurecloud` inputs and `ip_address` output have been removed. Public control access is now limited to AzureCloud.
The ingress NodePorts now deny other inbound sources, including the default
virtual-network allowance. `http_access_rules` is used only when the temporary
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
