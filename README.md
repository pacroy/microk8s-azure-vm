# Single Node MicroK8s on Azure VM

[![Lint Code Base](https://github.com/pacroy/microk8s-azure-vm/actions/workflows/linter.yml/badge.svg?branch=main)](https://github.com/pacroy/microk8s-azure-vm/actions/workflows/linter.yml)

This [Terraform](https://www.terraform.io/) project deploys and configures a single node [MicroK8s](https://microk8s.io/) cluster on single virtual machine in Azure cloud. The cluster can run small workloads that are non-critical while minimizing cost.

## Components

The following resources will be created:

- A virtual network with one `default` subnet associated with a network security group that allow:
  - Incoming SSH (randomized VM port) and kubectl (port 16443) traffic from AzureCloud
  - Incoming HTTP and HTTPS traffic to randomized NodePorts of the NGINX ingress controller from the Internet by default, or from configured IP ranges
- A Linux virtual machine (Ubuntu 24.04 LTS) deployed in the `default` subnet.
- A public IP for the public load balancer.
- A public load balancer that will route:
  - Incoming SSH traffics from a random port (20000-24999) to VM random SSH port (10001-16442).
  - Incoming kubectl traffics from a random port (25000-29999) to VM port 16443.
  - Incoming HTTP traffics to a random port (30000-31999) on the VM.
  - Incoming HTTPS traffics to a random port (32000-32767) on the VM.
  - Outbound traffics from the VM to the Internet via the public IP

The Linux virtual machine will also be initialized using [cloud-init](https://cloudinit.readthedocs.io/en/latest/) configuration that perform the following:

- Update and upgrade software packages
- Change SSH port
- Install the latest Kubernetes version of MicroK8s
- Enable dns, storage, and helm3 plugin services
- Configure the cluster IP and DNS and generate KUBECONFIG file
- Use [Helm](https://helm.sh/) to install:
  - [NGINX Ingress Controller](https://docs.nginx.com/nginx-ingress-controller/) (F5 NGINX)
  - [cert-manager](https://cert-manager.io/docs/)
  - [Let's Encrypt](https://letsencrypt.org/) Production ACME [cluster-issuer](https://github.com/pacroy/cluster-issuer-helm)
- Configure unattended OS upgrades
- Setup automatic weekly reboot on Sunday at 00:30 UTC

## Prerequisites

- [Terraform CLI](https://www.terraform.io/downloads)
- An active Azure subscription, create a resource group you want to deploy to
- [Azure CLI](https://docs.microsoft.com/en-us/cli/azure/install-azure-cli), [log in to Azure Cloud](https://docs.microsoft.com/en-us/cli/azure/authenticate-azure-cli) and [change to the subscription](https://docs.microsoft.com/en-us/cli/azure/manage-azure-subscriptions-azure-cli#change-the-active-subscription) you want to deploy to
- [kubectl](https://kubernetes.io/docs/tasks/tools/#kubectl)
- Clone this repository to your computer

## Usage

### A. Create Terraform Workspace

1. Go to [Terraform Cloud](https://app.terraform.io/) and create a new workspace.

2. Choose `CLI-driven workflow`.

3. Name your workspace and click `Create workspace`.

### B. Execute Apply

There are 2 ways to execute your workspace:

- [Remote Execution](#remote-execution)
- [Local Execution](#local-execution)

#### Remote Execution

Use this method if you have [Azure service principal](https://learn.microsoft.com/en-us/azure/active-directory/develop/app-objects-and-service-principals) with client ID and secret. Otherwise, use [Local Execution](#local-execution).

1. In your Terraform workspace, go to *Variables*.

2. Add the following `Terraform variables`:

    | Variable            | Description                                                         |
    | ------------------- | ------------------------------------------------------------------- |
    | resource_group_name | Resource group name to provision all resources.                     |
    | suffix              | Suffix of all resource names.                                       |
    | http_access_rules   | Optional named IP ranges allowed to access HTTP and HTTPS.          |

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
    terraform apply -var resource_group_name="your_resource_group" -var suffix="your_instance_suffix"
    ```

    To restrict HTTP and HTTPS access to specific IP ranges, add `-var http_access_rules` like this:

    ```sh
    terraform apply -var resource_group_name="your_resource_group" -var suffix="your_instance_suffix" -var 'http_access_rules=[{name="AllowOffice",source_ip_ranges=["192.0.2.0/24","198.51.100.0/24"]},{name="AllowPartner",source_ip_ranges=["203.0.113.0/24"]}]'
    ```

    `source_ip_ranges` accepts IP addresses or CIDR ranges. A single entry can also be an Azure service tag, for example `["AzureFrontDoor.Backend"]`. Rules are assigned priorities 200, 210, and so on in list order. With no rules, HTTP and HTTPS are accessible from the Internet.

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

8. You can get your server ingress public IP address using this command:

    ```sh
    echo "IP: $(terraform output -json public_ip | jq -r ".ip_address")"
    ```

9. Configure your DNS record to point to the IP address accordingly.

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

### NSG inbound rules

The `ip_address`, `ip_address_list`, and `allow_kubectl_from_azurecloud` inputs and `ip_address` output have been removed. Public control access is now limited to AzureCloud. Configure `http_access_rules` to restrict public HTTP/HTTPS access; otherwise it remains open to the Internet. Azure's default `AllowVnetInBound` rule still allows traffic from the virtual network and connected networks, so these settings do not restrict private access.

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
