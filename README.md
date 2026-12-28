# K3S Ansible deploy for Ovirt *(and VMWare)*


# Contents
* [Introduction](#introduction)
* [Information](docs/Information.md#information) (Supported OS, Featues, Design etc)
* [Template prepare](docs/Templates.md#template-prepare) (Packer, Manual prepare)
* [How to deploy](#how-to-deploy)
    * [CI/CD Variables](#cicd-variables)
    * [Images, filesystems and NIC names on virtualizations](#images-filesystems-and-nic-names-on-virtualizations)
    * [Profiles](#profiles)
    * [Example profile](#example-profile)
    * [Config and full example](#config-and-full-example)
    * [Full config](#full-config)
    * [Deploy](#deploy)
    * [Deploy examples](docs/Deploy_examples.md#deploy-examples)
* [Additional info](docs/Additional_info.md#additional-info) (Sops, Velero, updates)
* [Todo](#todo)
* [Known problems](#known-problems)



## Introduction
Deploy the K3s Ansible setup that was built as part of my Kubernetes learning, with a view to a potential migration from Docker Swarm. I checked out Cluster API, but for oVirt, it looks like development has been abandoned

I just wanted something to simplify Kubernetes deployment—giving me a docker swarm init/join-like experience without having to deal with a 'ton' of YAML files.

The goal is to set up a k3s cluster completely from scratch, including building and pushing the images for the cluster.

The Ansible deployments were written in a rush, so they're a bit messy, I'm not Ansible expert either Kubernetes, and yes, AI helped cut down the time spent building many of the Jinja filters.

I'm also leaving some important info here for my own so I don't lose it, like how to create SOPs, backups, etc

## Alert
⚠️ This project is for personal use and may not be actively maintained.

## How to deploy

### CI/CD Variables
These variables should be set in CI/CD. If you use local Makefile, please check directory: deploy-sample-for-makefile. All vars starts with capital letter can be set multiple times.
[Example all environment variables](docs/Variables.md#example-variables)


<table>
  <thead>
    <tr>
      <th>Name</th>
      <th>Type</th>
      <th>Req</th>
      <th>Format / Info</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td>ansible_ssh_priv_key_BASE64</td>
      <td>Var/Mask</td>
      <td>🟢</td>
      <td>&lt;base64_ssh_priv_key&gt;<br><br><i>SSH privkey encoded in Base64</i></td>
    </tr>
    <tr>
      <td>ansible_ssh_pub_key_BASE64</td>
      <td>Var</td>
      <td>🟢</td>
      <td>&ltbase64_ssh_pub_key;&gt;<br><br><i>SSH pubkey encoded in Base64</i></td>
    </tr>
    <tr>
      <td>vm_user</td>
      <td>Var/Mask</td>
      <td>⚪</td>
      <td>&lt;login&gt;:&lt;sha512_base64_pass&gt;:&lt;base64_ssh_pub_key&gt;<br><br><i>If specified, user with hashed password and pub key will be created on VM via cloud-init</i></td>
    </tr>
    <tr>
      <td>vm_root</td>
      <td>Var/Mask</td>
      <td>⚪</td>
      <td>&lt;sha512_base64_pass&gt;:&lt;base64_ssh_pub_key&gt;<br><br><i>If specified, root password will be set and pubkey via cloud-init and allow login directly on root. PermitRootLogin setting is in deploy-config.yaml</i></td>
    </tr>
    <tr>
      <td>FLUX_repo_token_&lt;name&gt;</td>
      <td>Var/Mask</td>
      <td>⚪</td>
      <td>&lt;user&gt;:&lt;token&gt; if auth_type = token<br><br><i>&lt;name&gt; is repo name from deploy_config.yaml.</i></td>
    </tr>
    <tr>
      <td>FLUX_repo_sshkey_&lt;name&gt;</td>
      <td>Var/Mask</td>
      <td>⚪</td>
      <td>-----BEGIN OPENSSH PRIVATE KEY\n... if auth_type = ssh<br><br><i>&lt;name&gt; is repo name from deploy_config.yaml.</i></td>
    </tr>
    <tr>
      <td>FLUX_repo_sshhost_&lt;name&gt;</td>
      <td>Var</td>
      <td>⚪</td>
      <td>github.com ssh-ed25519 AAAAC3NzaC1... if auth_type = ssh<br><br><i>&lt;name&gt; is repo name from deploy_config.yaml.</i></td>
    </tr>
    <tr>
      <td>FLUX_repo_sops_&lt;name&gt;</td>
      <td>Var/Mask</td>
      <td>⚪</td>
      <td>&lt;AGE-SECRET-KEY-first...&gt; \n&lt;AGE-SECRET-KEY-second...&gt;<br><br><i>&lt;name&gt; is repo name from deploy_config.yaml. Sops priv key if required.</i></td>
    </tr>
    <tr>
      <td>flux_oauth2_secret</td>
      <td>Var/Mask</td>
      <td>⚪</td>
      <td>&lt;just client secret&gt;<br><br><i>If enabled OAuth2 for flux web UI, this token is used to Oauth2.</i></td>
    </tr>
    <tr>
      <td>openbao_role_secret</td>
      <td>Var/Mask</td>
      <td>⚪</td>
      <td>&lt;just secret for app_role&gt;<br><br><i>If enabled openbao integration in ESO.</i></td>
    </tr>
    <tr>
      <td>OVIRT_connection_&lt;name&gt;</td>
      <td>Var/Mask</td>
      <td>⚪</td>
      <td>https://&lt;login&gt;:&lt;pass&gt;@&lt;ovirthost&gt;/ovirt-enagine/api<br><br><i>Login / pass and url for ovirt/olvm, can be multiple vars with correct names as in deploy-config.yaml.</i></td>
    </tr>
    <tr>
      <td>VMWARE_connection_&lt;name&gt;</td>
      <td>Var/Mask</td>
      <td>⚪</td>
      <td>https://&lt;login&gt;:&lt;pass&gt;@&lt;vcenter&gt;<br><br><i>Login / pass and url for vcenter, can be multiple vars with correct names as in deploy-config.yaml.</i></td>
    </tr>
    <tr>
      <td>REGISTRY_&lt;name&gt;</td>
      <td>Var/Mask</td>
      <td>⚪</td>
      <td>&lt;user&gt; : &lt;pass&gt;@&lt;repo_host&gt;<br><br><i>Adds to k3s registry auth, can be multiple vars for diffrent registries.</i></td>
    </tr>
    <tr>
      <td>SECRET_ESO_&lt;name&gt;</td>
      <td>File/Mask</td>
      <td>⚪</td>
      <td>&lt;file secret in yaml&gt;<br><br><i>For testing if don't have e.g. openbao, adds this secret to ESO as local kubernetes secret, yaml can have ca.crt, tls.crt, tls.key., match with config in yaml required. "-" and "_" changes into dots. Have to encode in base64 for masked values. See example SECRET_my_domain_com.secret-preBase64 and SECRET_my_domain_com.secret.</i></td>
    </tr>
    <tr>
      <td>DNS_tsig_&lt;name&gt;</td>
      <td>Var/Mask</td>
      <td>⚪</td>
      <td>&lt;keyname&gt;:&lt;keyalg&gt;:&lt;keysecret&gt;<br><br><i>TSIG key for rfc2136 used by certmanager and/or external_dns.</i></td>
    </tr>
    <tr>
      <td>backup_s3_key</td>
      <td>Var/Mask</td>
      <td>⚪</td>
      <td>&lt;access_key_id&gt;:&lt;aws_secret_access_key&gt;<br><br><i>For S3 auth if using Velero</i></td>
    </tr>
    <tr>
      <td>backup_repo_pass</td>
      <td>Var/Mask</td>
      <td>⚪</td>
      <td>Password for Kopia backup<br><br><i>eg: openssl rand -base64 48, if using Velero</i></td>
    </tr>
    <tr>
      <td>phpipam_token</td>
      <td>Var/Mask</td>
      <td>⚪</td>
      <td>Token for phpipam<br><br><i>generated in phpipam</i></td>
    </tr>


  </tbody>
</table>

### Images, filesystems and NIC names on virtualizations:
Packer has been prepared for automatic create/upload templates [here more info about pakcer](docs/Packer.md#packer-ovirt). On images created by packer, interfaces are named as eth0 *(net.ifnames=0 biosdevname=0)*

⚠️ Check name of interfaces in cloud-image images/prepared image. Below is example:
| cloud-image         | OLVM       | VMWARE     |
| ------------------- | ---------- | ---------- |
| Ubuntu 26           | enp1s0     | ens192     |
| OracleLinux 10      | eth0       | ens33      |
* **Hardware Version 13** is minimal on VMware when we want CSI driver to work.

* Ovirt/OLVM: on created VM: __Remove from VM all network interfaces__, Attach new disk qcow2 as OS or __Check disk as bootable__ after attach *(automatic extend filesystem works by searching disk with bootable option)*
* VMWare: on created VM: __Remove from VM all network interfaces__, OS disk should be at SCSI 0:0 *(automatic extend filesystem works by resize disk at SCSI 0:0)*

### Config and full example
Entire config for vms, k3s etc is in one yaml file. Check [Full config example](docs/Config.md#example-config) with all possible options. Most playbooks can be enabled/disabled as we need (defalt enabled: false)

### Profiles
All components versions are in separate yaml config in *profiles* directory. Image has prepared profiles for test as in dicretory on github. If we want upgrade env we have to create new profile with updated versions.

### Example profile
All components versions are in separate yaml config in *profiles* directory. Image has prepared profiles for test as in dicretory on github. If we want upgrade env we have to create new profile with updated versions.
[Example profile](docs/Profiles.md#example-profile)

### Deploy
**1. Clone repo or copy folder example_deploy:** *(prepared two folders, example_deploy/minimal and example_deploy/full)*
```
git clone https://github.com/luksiol/k3s-ansible-ovirt.git
cd example_deploys/minimal-cluster-ovirt or other
```
**2. Prepare ansible ssh priv/pub keys and user password, pub key, encode it in base64, e.g.:**
```
cat ~/.ssh/id_rsa.pub | base64 | tr -d '\n'
pass: ```mkpasswd -m sha-512 | tr -d '\n' | base64 | tr -d '\n'
```
**3. Fill required environment variables, it depend on the options used:**
```
vi .env
```
**4. Define what the cluster should look like:** *(check NIC names)*
```
vi deploy.yaml
```
**5. If want using own deploy profile:**
```
vi myprofile.yaml
```
change profile name in deploy.yaml

**6. Prepare VM Templates and VLANs in Ovirt or VMWare** *(vmware not well tested)*

**7. Run:**

```
docker run --rm \
--env-file <ENVFILE> \
-v <DIR_WITH_CONFIG>:/deploy:ro \
ghcr.io/luksiol/k3s-ansible-ovirt:<version>
<CONFIG_FILE_NAME>
```

### Deploy examples

[More examples](docs/Deploy_examples.md#deploy-examples)


## Todo:
* Support image proxy repositories
* Check if CNI changed after first deploy and don't allow for this
* Firewall manage, actual just disable firewall (Selinux too)
* Monitoring / Observability
* Tests - no all options were tested
* Auto restart if secrets has been changed e.g. in external-dns tsig.
* Add no_log for many ansible tasks



## Known problems
* Setting __cloud_init_persist = true__ causes cloud_init to be saved into the VM configuration, without it, achieving idempotency is problematic.
* ~~Install GatewayApi CRDs~~ (more recent k3s has builtin gatewapi crds) or creating Namespace for flux repo at second run report changes, manifests in k3s was verified and there are no changes, probably the fault of the ansible module. I don't know why Ansible reports changes, third run doesn't reports it.
* If we want change kubvip to metallb or metallb to kubevip on working cluster, have to invoke: kubectl delete svc traefik -n gateway-system
* No support for topology / storage (because Ovirt)
* This is not a problem but design, when destroying env, all not boot disks will be detached from VMS before remove then (not tested od vmware)
* When destroying env, DNS entries from external dns in kubertnetes can not been removed when get kubeconfig will fail, this stage must have allow_fail = true, because it's one of the first job when me deploy new env.
* If defined state drained in VM at first deploy, playbook node_prepare will fail, because VM will be exists but not running


