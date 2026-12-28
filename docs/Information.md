## Information

* [Supported OS](Information.md#supported-os)
* [Features](Information.md#features)
* [Used compontents and design](Information.md#used-compontents-and-design)
* [Networking](Information.md#networking)
* [Custom labels](Information.md#custom-labels)
* [Ansible host inventory](Information.md#ansible-host-inventory)


### Supported OS
* OracleLinux UEK (tested only on OL 9 on Ovirt and OL 10 on Vmware, firewall and selinux disabled)
* Ubuntu (tested on Ubuntu 26, Unattended-Upgrades and firewall disabled)

### Features
* Fully automated deploy on __Ovirt__/__OLVM__/__VMWare__ using cloud-init
* Can build k3s across more than one Ovirt cluster and Vmware cluster *(topology for PVC in Ovirt is not supported so don't use in this case any PVC)*
* Resize disks and fs on provisioning VMs via cloud-init / Ansible / systemd OneShoot service
* Full lifetime cycle of VM and cluster by Ansible. States like drain, stopped, absent, running working in Ansible *(eg when set absent, drained, stopped, Ansible first will do cordon node, and detach PVC for sure)*, possible using external DNS and phpipam for full automated deploy *(ip managment for nodes, api vip, workload vip should works, dns entries too without workloads dynamic names as we can defined custom in httproute)*
* Ready for CI/CD (tested on Gitlab)
* Support profiles, e.g. for update k3s versions and compontents, we can create profile and test this on test env.
* Possibly enable scheduler for updates in crontab and use kured (dnf automatic and unattended-upgrades are disabled)
* Should working without Ovirt/Vmware, just create VMs allow ssh access, provide Ansible SSH keys and run with ```--skip-tags vms```


### Used compontents and design
Of course it's normal kubernetes cluster so always you can deploy what you want. These components can be deployed with limited configration options by Ansible. I chose components that I might actually need in my environment.
* __One VIP for API__, __One VIP for Workloads__
* KubeVIP required for api VIP, L2 / BGP should work
* KubeVIP or MetalLB for workload VIP, L2 / BGP should work
* Flannel as default, calico and cilium only for testing
* __Only Gateway API support__ (no ingress, as i know ingress is obsolete)
* Traefik as Gateway, one Gateway for entire cluster, if deploy Gateway - __ESO__ is required
* External Secrets Operations, with OpenBao support approle and local secrets deployed from CI/CD vars
* CertManager e.g. we want let's encrypt with rfc2136 support
* FluentBit for Graylog integration
* Flux Operator
* Ovirt CSI, VMware CSI
* NFS CSI with interal deploy on Ovirt CSI or external nfs server
* External DNS with rfc2136 support
* Kured and crontab on VMs for schedule security updates
* Upgrade Plans from K3s
* Velero as additional backup for PVC
* PHPIpam
* k9s, flux cli , velero cli, helm installed on control-plane nodes for user root
* All machines have /etc/hosts entries by generated inventory, ansible runner uses ansible_host, so can deploy environment without dns entries. 
* At join and etc, __FQDN__ used as set as /etc/hostname on VMs. So VM names and node names have __FQDN__ have to match.

### Support phpIPAM
* if using, get first ip for API, second for Workload, rest for nodes.


### Networking
I focused on flannel and kubevip/metallb (both L2 and BGP should work) as it has to be simplest cluster as possible, but leave unfinished Calico and Cilium configuration as I was playing with both. KubeVIP for API VIP is installed always. Node selectors and affinity for cilium/calico not finished.

BGP was tested only a little bit, on Bird.

⚠️ When __taint_control_plane=false__, can't use bgp for api and workload because port tcp/179 conflict exists on control-plane. Diffrent bgp port not supported at now in ansible. When using Kube VIP for workload_lb, two DaemonSets are created, one for CP other for SVC

Configurations that should work:


| vip_ha  | cni_provider     | api_ha | workload_lb | workload_ha | works? |  info                                                                  |
| ------- | ---------------- | -------| ----------- | ----------- | ------ | ---------------------------------------------------------------------- |
| kubevip | flannel          | l2/bpg | metallb     | l2/bgp      | 🟢     |                                                                        |
| kubevip | flannel          | l2/bgp | kubevip     | l2/bgp      | 🟢     |                                                                        |
| kubevip | calico           | l2/bgp | metallb     | l2/bgp      | 🟢     |                                                                        |
| kubevip | calico           | l2/bgp | kubevip     | l2/bgp      | 🟢     |                                                                        |
| kubevip | calico           | l2/bgp | calico      | l2/bgp      | 🔴     | not finished                                                           |
| kubevip | cilium           | l2/bpg | metallb     | l2/bgp      | 🟢     | cilium replaces kubeproxy                                              |
| kubevip | cilium           | l2/bgp | kubevip     | l2/bgp      | 🟢     | cilium replaces kubeproxy                                              |
| kubevip | cilium           | l2/bgp | cilium      | l2          | 🟢     | workload l2 can be handled by cilium, cilium replaces kubeproxy        |
| kubevip | cilium           | l2/bgp | cilium      | bgp         | 🔴     | not finished                                                           |

### Custom labels
Three custom labels maintain by ansible itself:
* __custom-role__: worker (if exists on node, traefik and apps will be deployed)
* __custom-status__: running / drained  *(for DaemonSets kubevip/metallb, when node is drained set as custom-status=drained on node worker, otherwise they will continue l2 announcements)*
* __custom-node-env: &lt;virt&gt;-&lt;name&gt;__: not used but indicates which hypervisor is used and env name
* Tried to make controllers like ovirt-csi, nfs-csi, vmware-csi works on control-planes with hardcoded replica = 1. If node can be worker node like control-plane, has custom-role: worker. Additional labels can be set to every host in yaml.

### Ansible host inventory
Host inventory is auto generated from deploy config.yaml and printed when deploy started. Also when using IPAM, ansible will print IPs.