# Data Platform on Kubernetes with Terraform and Ansible

This repository contains a hands-on Infrastructure as Code project. It builds a small Kubernetes cluster on local Multipass virtual machines, deploys a data platform, loads a sample transaction dataset, and verifies that the data can be queried with SQL.

The project is designed for learning and local experimentation. The manifests use local-path persistent volumes and a single HDFS NameNode, so this setup is not intended for production workloads.

## What the project builds

Terraform creates one Ubuntu control-plane VM and two worker VMs by default. Ansible configures the machines and installs [k3s](https://k3s.io/). Kubernetes then runs the data platform in the `data` namespace.

| Component | Purpose | Kubernetes resources |
| --- | --- | --- |
| PostgreSQL | Stores Hive Metastore metadata | StatefulSet, Service, ConfigMap, Secret, PVC |
| HDFS NameNode | Manages HDFS metadata and file locations | StatefulSet, Service, PVC |
| HDFS DataNodes | Store HDFS data blocks | StatefulSet, PVCs |
| Hive Metastore | Catalogs databases and tables; uses PostgreSQL | Deployment, Service, ConfigMap |
| HDFS load Job | Copies the supplied CSV into HDFS at `/raw/transactions.csv` | Job |
| Spark Job | Reads the CSV, adds a date column, and writes a Parquet table | Job, ConfigMap, ServiceAccount and RBAC |
| Trino | Queries the Hive table with SQL | Coordinator and worker Deployments, Service, ConfigMap |

The data path is:

```text
donnees/transactions.csv
        │
        ▼
HDFS /raw/transactions.csv
        │
        ▼
Spark transforms CSV to Parquet ───► HDFS /warehouse/banque.db/transactions
        │                                      │
        └── registers table ─► Hive Metastore ◄┘
                                  │
                                  ▼
                            Trino SQL queries
```

Services communicate using Kubernetes Service DNS names such as `hdfs-namenode`, `hive-metastore`, and `postgres` rather than pod IP addresses.

## Repository layout

```text
.
├── plateforme.sh                  # Main lifecycle commands
├── verifier.sh                    # End-to-end health and data checks
├── donnees/transactions.csv       # Sample transaction data
├── outils/installer_outils.sh     # Checks and installs workstation tools
├── terraform/multipass/           # VM, SSH key, and Ansible inventory
├── ansible/                       # Machine setup, k3s, and platform deployment
└── kubernetes/                    # Kubernetes manifests for the data platform
```

Terraform generates the SSH key, Ansible inventory, and kubeconfig when the infrastructure is created. These are local runtime files and should not be committed.

## Requirements

- Linux (Ubuntu or Fedora), macOS, or Windows with WSL 2 and Ubuntu
- Terraform 1.9 or later
- Ansible Core 2.16 or later
- Multipass 1.16 or later
- `kubectl` and Helm
- Internet access for VM setup, Kubernetes images, and the JDBC driver
- About 20 GB of free disk space
- 16 GB of RAM recommended: the default three VMs reserve 3 GB each. Step 6 adds a fourth VM and raises the reservation to about 12 GB.

The tool installer checks installed versions and installs missing tools on supported systems. On WSL, Multipass must be installed on Windows and callable from the WSL environment.

## Quick start

Run commands from the repository root:

```bash
chmod +x plateforme.sh outils/installer_outils.sh verifier.sh
./plateforme.sh outils
./plateforme.sh up
```

`up` performs the following actions:

1. Checks the workstation tools.
2. Initializes and applies Terraform in `terraform/multipass`.
3. Generates the VMs, SSH key, and Ansible inventory.
4. Installs the required Ansible collection and runs the playbook.
5. Deploys the data platform and runs `verifier.sh`.

The first run downloads VM packages and container images and can take several minutes. Terraform and Ansible are designed to be rerun against the existing environment.

## Useful commands

### Check the cluster

Ansible sets `KUBECONFIG` for its local Kubernetes tasks. For direct `kubectl` commands, export it from the repository root:

```bash
export KUBECONFIG="$PWD/kubeconfig"
kubectl get nodes -o wide
kubectl get pods,services,pvc -n data -o wide
./plateforme.sh verifier
```

To query the table directly:

```bash
kubectl exec -n data deploy/trino-coordinator -- \
  trino --output-format=ALIGNED --execute \
  'SELECT type_operation, count(*) AS nb, round(sum(montant)) AS total_mad, sum(est_fraude) AS fraudes FROM hive.banque.transactions GROUP BY type_operation ORDER BY nb DESC'
```

### Run Ansible again

From the repository root:

```bash
cd ansible
ansible-playbook site.yml
```

Run only the machine and k3s setup, or only the platform deployment, with tags:

```bash
ansible-playbook site.yml --tags kubernetes
ansible-playbook site.yml --tags plateforme
```

The platform playbook compares manifests with the live cluster before applying them. A second run with no changes should report `changed=0`. Kubernetes Jobs are one-shot resources: an already completed Spark Job does not run again just because the unchanged manifest is applied. To run it again, delete the existing Job and rerun the platform tasks:

```bash
kubectl delete job -n data spark-transactions
cd ansible
ansible-playbook site.yml --tags plateforme
```

### Stop and recreate the environment

`down` destroys the Terraform-managed VMs and removes the kubeconfig:

```bash
./plateforme.sh down
```

To rebuild from scratch:

```bash
./plateforme.sh up
```

For the TP rebuild exercise, save the current inventory before destroying the environment, then compare it after rebuilding:

```bash
cp ansible/inventaire.ini inventaire-avant.ini
./plateforme.sh down
./plateforme.sh up
diff inventaire-avant.ini ansible/inventaire.ini
```

The VM IP addresses may change after recreation. The generated inventory and kubeconfig are refreshed automatically. Run `./plateforme.sh down` when you are finished to release the VM resources.

## Configuration and scaling

The defaults reproduce the initial three-node setup:

- `terraform/multipass/terraform.tfvars`: `nb_workers = 2`, `memoire = "3G"`
- `ansible/group_vars/all.yml`: `hdfs_datanodes: 2`, `trino_workers: 1`

For the TP scaling exercise, increase these values as directed by the TP: add one Terraform worker, increase the HDFS DataNode count, and increase the Trino worker count. Apply the Terraform change first, then rerun Ansible:

```bash
terraform -chdir=terraform/multipass plan
terraform -chdir=terraform/multipass apply
cd ansible
ansible-playbook site.yml
```

Before the full teardown-and-rebuild exercise, restore the values required by that exercise. VM memory is reserved on the host, so account for the additional 3 GB when adding a worker.

## Failure and recovery exercises

The TP uses this environment to observe Kubernetes recovery behavior:

- Deleting a Trino worker pod causes its Deployment to create a replacement.
- Deleting an HDFS DataNode pod causes its StatefulSet to recreate the same pod identity with its persistent volume.
- Stopping a VM makes its Kubernetes node unavailable. Pods on that node recover according to their controller type and storage constraints.

Pod placement can vary. Before stopping a VM, check `kubectl get pods -n data -o wide` and identify which node currently hosts the workload the exercise is intended to interrupt. A StatefulSet pod using local storage cannot safely move its data to another VM.

## Generated and sensitive files

The `.gitignore` excludes generated state and credentials, including:

- `.ssh/` and `kubeconfig`
- `ansible/inventaire.ini`
- Terraform provider caches, generated files, and state files
- `inventaire-avant.ini` and logs

Terraform state contains infrastructure details and the generated SSH key material. Keep it local and do not commit it. The PostgreSQL password is generated as a Kubernetes Secret and is not stored in the repository.

## Troubleshooting

- **kubectl connects to `localhost:8080` or cannot find the cluster:** from the repository root, run `export KUBECONFIG="$PWD/kubeconfig"`.
- **Ansible reports an unreachable VM:** run `multipass list`; start a stopped VM with `multipass start <vm-name>`. If a VM was deleted, recreate Terraform-managed machines with `terraform -chdir=terraform/multipass apply`.
- **A pod is Pending:** inspect `kubectl describe pod -n data <pod-name>` for scheduling or memory constraints.
- **The Spark pod is Completed:** this is the expected state after the Spark Job succeeds. Its temporary executor pods are removed after completion.
- **A service is not ready:** inspect `kubectl get pods -n data -o wide` and `kubectl describe` or `kubectl logs` for the affected resource.
- **Image download errors:** check Internet access and retry after the registry becomes available; avoid destroying the cluster unless a rebuild is necessary.

