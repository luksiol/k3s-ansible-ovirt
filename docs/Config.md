## Config

### Roles in config
Every host in the configuration may hold one of two roles: __server__ or __agent__. In addition, one of the servers can have a dedicated __nfs__ role.
```
      k3s:
        role: "nfs"  #server / agent /nfs 
        nfs_on_dedicated_disk: true
        # nfs_dir: /mynfs      # used only when using role nfs, only one nfs server for entire cluster, defualt /var/nfs
 ```
If we using nfs for server role special option can be passed __nfs_on_dedicated_disk__. This will create additional disk for nfs storage share, mount this on __nfs_dir__. When nfs_on_dedicated_disk is true option disk_size eg: "99GiB" will expand only __nfs_dir__. This is for extra security and to keep NFS data on a separate disk. If the environment is destroyed, the disk remains because it is not a system disk.

⚠️ __Warning!__ If you redeploy env and disks at specific name exists, it will be automatically attached to the virtual machine, this works only on Ovirt.

### Example config

With all possible options, check directory __example_deploys__ for more simple configs.

```yaml
k3s:
  profile: "default"
  settings:
    secrets-encryption: true  #Encrypt secrets in etcd
    audit_enabled: false  # Used for debug ovirt-node-plugin csi
    cluster_name: "demo"  # Cluster name used in fluentbit and IPAM if using - should be uniqe for IPAM subnet if using
    network_provider: "flannel" # [ flannel | calico | cilium ] # Flanell is enough for me, calico and cilium not finished but still should work
    api_hostname: "k3s-demo.internal"
    #api_vip: "192.168.1.196"
    api_vip: "ipam"  # [ ipam | ip_address ] if IPAM gets first ip for API VIP, second IP for Workload and anothers for vms, so we can add another nodes later
    api_ha_mode: 'l2'   # [ bgp | l2 ] if bgp, configure bgp, if other option configure kube_vip with l2, calico BGP dropped so stay with kubevip
    #workload_vip: "192.168.1.197"
    workload_vip: "ipam"  # [ ipam | ip_address ]
    workload_lb: "kubevip" # [ metallb | kubevip | cilium ] # Calico dropped, metallb/kubevip works with flannel. Metallb and kubevip together can't use bgp when taint control-plane is false, when network_provider is cilium we can use cilium as l2
    workload_ha_mode: 'l2'   # [ l2 | bgp ] bgp works only with kubevip and metallb
    ca:
      certs_expiration_days: 3652    # Use whenever custom_ca enabled or not, default is one year
      custom_ca: true      # Enable or not generate own CA, default is for 10years
      custom_ca_expiration_days: 12610  # Lifetime of CA in days
    taint_control_plane: false       # If false, control-plane node can be gateway, input traffic etc... if one node env... you have to enable it, if false control-plane is only control-plane with important controllers like ovirt-csi
    bgp:   # Used only if mode bgp, normal not picked up
      peer_as: 65000                      # AS router
      peer_ip: 100.66.0.1                 # IP router
    datastore:
      type: 'etcd'  #  [ etcd | database ], if database we need fill connection string
      connectstring: "mysql://k3s:kube@tcp(mariadbserver.internal:3306)/k3s"   # Not used if type: etcd

  ############## WARNING change CNI is not supported
  flannel:
    encapsulation: "host-gw"  # I have same network on nodes, so host-gw is enough for me, not tested other options like vxlan
  calico:    # if using calico, i dropped calico support, flanell is enough for me
    encapsulation: "None" # IPIP, VXLAN, IPIPCrossSubnet, VXLANCrossSubnet, None  -  If same subnet = None, most safe VXLANCrossSubnet (some hosts in same subnet some not)
    linuxDataplane: "Nftables"  # Iptables, BPF, VPP, Nftables
  cilium:
    hubble: false # [ true | false ], no other options, cilium dropped, like calico

  ipam:
    enabled: true
    state: present
    provider: phpipam      # only phpipam supported at this moment and only one subnet for entrire environment
    phpipam:               # so if we create using two clusters, check VLAN names and SUBNET ID in ipam for match
      url: https://phpipam.internal/
      app_id: "myapp"
      subnet_id: 7


  upgrade_plans:
    enabled: true
    state: present

  metallb:
    enabled: true # Enabled true will include role, state is determinated by workload_lb settings: metallb
  traefik:
    enabled: true  # Enabled true will include role        INFO: Gateway need traefik and eso
    state: present  # State will install or uninstall
    dashboard:            # Dashboard auth not implemented, i don't need at all dashboard
      state: absent
      prefix: "/dashboard"
  gateway:
    enabled: true
    state: present
  certmanager:
    enabled: true
    state: present
    clusterissuers:     # Only RFC 2136 working and HTTP01, tested on step-ca
      - name: letsenrypt-http
        state: present
        type: http01
        email: myemail@mydomain.com
        url: https://step-ca.internal:9000/acme/acme/directory
        ca: |
          -----BEGIN CERTIFICATE-----
          LOCAL CA STEP-CA for test
          -----END CERTIFICATE-----

      - name: letsenrypt-dns
        state: present
        type: rfc2136
        email: myemail@mydomain.com
        url: https://step-ca.internal:9000/acme/acme/directory
        rfc2136:
          nameserver: "192.168.1.121:53"
          tsig_dns: "mydns1"                 # From CI/CD Vars   DNS_tsig_mydns1
        ca: |
          -----BEGIN CERTIFICATE-----
          LOCAL CA STEP-CA for test
          -----END CERTIFICATE-----

    certificates:
      - name: first-com
        state: present
        issuer_name: letsenrypt-http
        namespace: "gateway-system"     # gateway-system is default if omit
        dns_names:
          - "first.com"
        add_to_gateway:
          state: present
      - name: second-com
        state: present
        issuer_name: letsenrypt-dns
        dns_names:
          - "second.com"
          - "*.second.com"
        add_to_gateway:
          state: present
      - name: third-com
        state: present
        issuer_name: letsenrypt-dns
        dns_names:
          - "*.third.com"
        add_to_gateway:
          state: present

  eso:
    enabled: true
    state: present
    kubernetes_local:      # Kubernetes provider for local certs
      enabled: true
      state: present
      interval: "5m"  # refreshInterval in ExternalSecret for all local secrets
      secrets:
        - name: "mydomain_internal" # CI/CD variable named SECRET_ESO_<name>, only <name> put here
          add_to_gateway:
            state: present
            wildcard: true
          namespace: "gateway-system"    # gateway-system is default if not specified
    openbao:         # OpenBao provider CI/CD eso_openbao_role_secret with <role_id>:<secret_id>  var type Inline
      enabled: true   # OpebBao provider in ESO doesn't refresh tokens, so using approle, but check mac_ttl and ttl in openbao settings
      state: present
      interval: "5m"  # refreshInterval in ExternalSecret for all stores
      url: "https://openbao.internal"
      stores:
        "ssl-certs":
          - name: "mydomain.com"
            path: "manual/mydomain.com"
            add_to_gateway:
              state: present
              wildcard: true
            namespace: "gateway-system"    # gateway-system is default if not specified
            fields:
              crt: "crt"
              key: "key"
              ca: "ca"
          - name: "other-domain.com.pl"
            path: "manual/other-domain.com.pl"
            add_to_gateway:
              state: present
              wildcard: true
            namespace: "gateway-system"    # gateway-system is default if not specified
            fields:
              crt: "crt"
              key: "key"
              ca: "ca"
          - name: "testddd.test.local"
            path: "certmate/certificates/testddd.test.local"
            add_to_gateway:
              state: present
              wildcard: false
            fields:
              crt: "cert.pem"
              key: "privkey.pem"
              ca: "chain.pem"
  external_dns:   # Only rfc2136 is supported
    enabled: true
    state: present
    txtOwnerId: "{{ k3s.settings.cluster_name }}"
    policy: sync
    interval: 1m
    vms_records:       # Name is for vms, but it also can update VIP address too, this part is dpeloyed by ansible
      enabled: true    # If true, get fqdn VM example: k3s-demo01.externaldomain.com, search in zones on all servers matched externaldomain.com and add/remove entries with VM name, only rfc2136 supported
      state: present   # it's not required pass which dns, dns will match with zone
      dns_api_vip: present  # Add or not api_hostname record A
      type: rfc2136
    servers:
      - name: dns1
        state: present
        nameserver: 192.168.1.121:53
        type: rfc2136
        rfc2136:
          tsig_dns: "mydns2" # From CI/CD Vars   DNS_tsig_mydns2
        axfr: false          # Axfr should be enabled if we want auto destroy records
        zones: [ externaldomain.com, externaldomain.org, internal ]
        records:
          - hostname: apps.externaldomain.com
            type: A
            target: "{{ k3s.settings.workload_vip }}"
            ttl: 300  # Default is 600 if omit
            state: present
          - hostname: apps.externaldomain.org
            type: CNAME
            target: externaldomain.com
            ttl: 60
            state: present
      - name: dns2
        state: present
        nameserver: 192.168.1.121:53
        type: rfc2136
        rfc2136:
          tsig_dns: "mydns3" # From CI/CD Vars   DNS_tsig_mydns3
        zones: [ externaldomain2.com, externaldomain2.org ]
        axfr: true    # Axfr should be enabled if we want auto destroy records
        records:
          - hostname: apps.externaldomain2.com
            type: A
            target: "{{ k3s.settings.workload_vip }}"
            ttl: 300
            state: present
          - hostname: "alias.externaldomain2.org"
            type: CNAME
            target: apps.externaldomain2.com
            state: present
  fluentbit:
    enabled: true
    state: present
    cluster_name: "{{ k3s.settings.cluster_name }}"
    remote:
      - host: graylog.internal
        port: 12203
        name: gelf
        mode: tcp
  flux_operator:       # CI/CD flux_user_token, only one repo, another we add via flux gitops
    enabled: true
    state: present
    hostname: "k3s-flux.internal"   # Hostname where flux web gui can find, doesn't support prefixes
    gui_enabled: false
    auth:        # [ can omit or false], if you have DEX you can configure it right now, only admin ACL right now, it's for web GUI
      type: oauth2 # [ oauth2 ] only this supported
      auth_providers:
        oauth2:
          provider: OIDC
          clientID: "flux-operator-ui"
          issuerURL: "https://dex.internal"
          map:
            - name: admin
              state: present     # If you want change you have to absent first and change to present after changes
              role_oidc: my-ad-group
              role_flux: flux-web-admin
    repos:  # Flux main repo named flux-system
      - name: main
        state: present
        interval: 10m
        namespace: false # no targetNamespace or you can omit this
        prune: true
        kind: GitRepository # At now only GitRepository is supported, this is enough for me, as from main repo rest of the apps and repos are deployed
        create_kustomization: true  # Create kustomization or this repo
        url: "https://gitlab.internal/flux/sample-client.git"
        ref: "main"
        path: "prod"
        auth_type: false  # [ ssh | token ] CD/CD Var: FLUX_repo_token_main, and below ca.crt if required. If token <username>:<pass> format, if ssh -----BEGIN OPENSSH PRIVATE KEY-----\n....
        sops: present # if present search CD/VAR FLUX_repo_sops_main
        ca: |
          -----BEGIN CERTIFICATE-----
          LOCAL CA IF NEED
          -----END CERTIFICATE-----

      - name: main2
        state: present
        interval: 10m
        namespace: false # no targetNamespace or you can omit this
        prune: true
        kind: GitRepository # At now only GitRepository is supported, this is enough for me, as from main repo rest of the apps and repos are deployed
        create_kustomization: true  # Create kustomization or this repo
        url: "https://gitlab.internal/flux/myrepo.git"
        ref: "main"
        path: "prod/dex"
        auth_type: false  # [ ssh | token ] CD/CD Var: FLUX_repo_token_main, and below ca.crt if required. If token <username>:<pass> format, if ssh -----BEGIN OPENSSH PRIVATE KEY-----\n....
        sops: absent # if present search CD/VAR FLUX_repo_sops_main2
        ca: |
          -----BEGIN CERTIFICATE-----
          LOCAL CA IF NEED
          -----END CERTIFICATE-----

      - name: main3
        state: present
        interval: 10m
        namespace: podinfo
        prune: true
        kind: GitRepository
        create_kustomization: true  # Create kustomization or this repo
        url: "https://github.com/stefanprodan/podinfo.git"
        ref: "master"
        path: "./kustomize"
        auth_type: false  # If true CD/CD Var: FLUX_repo_token_main3

      - name: main4
        state: present
        interval: 1m
        namespace: false # no targetNamespace or you can omit this
        prune: true
        kind: GitRepository # At now only GitRepository is supported, this is enough for me, as from main repo rest of the apps and repos are deployed
        create_kustomization: true  # Create kustomization or this repo
        #url: "https://github.com/luksiol/k3s-sample-flux.git"
        url: "ssh://git@github.com/luksiol/k3s-sample-flux.git"
        ref: "main"
        path: "example-env"
        auth_type: "ssh"  # [ ssh | token ] CD/CD Var: FLUX_repo_token_main4, and below ca.crt if required. If token <username>:<pass> format, if ssh -----BEGIN OPENSSH PRIVATE KEY-----\n....
        sops: present # if present search CD/VAR FLUX_repo_sops_main4
        ca: false



  ovirt_csi:                   # Ovirt csi have hardcoded csi.ovirt.org driver name in containers, and doesn't support toplogy/zoning too
    enabled: true              # I leave possiblity to define diffrent storage class for each cluster but DON'T EVEN TRY THIS RIGHT NOW!
    state: present             # But ovirt-plugins is running on nodeselectors topology, so can run two ovirt envs, and add spec to 
    description_controler:     # This is custom small deployment to sync ovirt PVC in Ovirt Virtualization descriptions to identify it
      state: present
      prefix: "K3s {{ k3s.settings.cluster_name }}"
      mode: "description"  # [ description | description_with_labels | labels ]
      interval: "30m"          # For tests
    storage_classes:           # apps which PVC requests to bound specific hosts.
      - cluster: env1      # type connection name !!!!!!!! ONLY ONE ENV FOR ALL STORAGE_CLASSES
        name: ovirt-nvme      
        domain: v7000-31_nvme
        policy: Retain
        binding: WaitForFirstConsumer
        default: true
        state: present
      - cluster: env1      # type connection name !!!!!!!! ONLY ONE ENV FOR ALL STORAGE_CLASSES
        name: ovirt-nvme2
        domain: v7000-31_nvme
        policy: Retain
        binding: WaitForFirstConsumer
        default: false
        state: present
  # vmware_csi:
  #   enabled: true
  #   state: present            # TODO
  #   storage_classes:           # apps which PVC requests to bound specific hosts.
  #     - cluster: env3      # type connection name !!!!!!!! ONLY ONE ENV FOR ALL STORAGE_CLASSES
  #       name: vmware-nvme
  #       datastore:          #VMware managment of storage is diffrent than in ovirt, is left option for select storage policy or datastore url
  #         #type: policy     #  [ policy | datastoreurl ]
  #         #name: "Own Policy"
  #         type: datastoreurl     #  [ policy | datastoreurl ]
  #         name: "ds:///vmfs/volumes/145ebcbe-b05c0395-0000-000000000000/"
  #       policy: Retain
  #       binding: WaitForFirstConsumer
  #       default: true
  #       state: present
  nfs_csi:
    enabled: true
    state: present
    storage_classes:
      - name: nfs-internal-rwx
        type: internal  #[internal | external | builtin] When internal, stateful nfs-server will be created with pvc
        pvc_size: "13Gi"  #Can be expand online here
        storage_class: ovirt-nvme   # one of the storage_domains from ovirt csi, or you can [ omit ] or set [ default ]
        policy: Retain
        binding: WaitForFirstConsumer
        default: false
        state: present
      - name: nfs-internal2-rwx
        type: internal  #When internal, stateful nfs-server will be created with pvc
        pvc_size: "4Gi"  #Can be expand online here
        storage_class: default
        policy: Retain
        binding: WaitForFirstConsumer
        default: false
        state: present
      - name: nfs-external-rwx
        type: external  #When external, we using external nfs server
        server: external-nfsserver.internal
        share: '/'   # Used when external type, pasth on NFS server
        binding: WaitForFirstConsumer
        policy: Retain
        default: false
        state: present
      - name: nfs-builtin-rwx
        type: builtin  #When builtin, we using special nfs server
        binding: WaitForFirstConsumer
        policy: Retain
        default: false
        share: '/mynfs'  # default /var/nfs if omit
        state: present     

  velero:
    enabled: true
    state: present
    schedule: '0 1 * * *'   # Schedule as crontab when backup should be run
    ttl: '72h'              # How long backup should be keep
    s3:
      url: http://s3server.internal:3900/  # velero_s3_key and velero_repo_pas CI/CD env are used
      region: 'garage'
      bucket: 'k3s-dev'
  kured:
    enabled: true
    state: present
    #rebootDays: [sa]                    # time should be consistent with vms_settings auto_update
    rebootDays: [su,mo,tu,we,th,fr,sa]
    startTime: "01:00"
    endTime: "03:00"
    timeZone: "Europe/Wars    ca:
      certs_expiration_days: 3652    # Use whenever custom_ca enabled or not, default is one year
      custom_ca: true      # Enable or not generate own CA, default is for 10years
      custom_ca_expiration_days: 12610  # Lifetime of CA in daysaw"
    period: "1m"
    gracePeriod: 600
    drainTimeout: "600s"
    rebootDelay: "5m"
    #notifyUrl: "generic+https://urlfortesting.internal/kured.php"   # If empty not using
  k9s:
    enabled: true
    state: present
  helm:
    enabled: true
    state: present
  fluxcli:
    enabled: true
    state: present
  velerocli:             # The installed version is the same as installed helmchart appversion.
    enabled: true
    state: present



  # Trusted CAs used in system-wide trusted certs (registry k3s too) and for bundle config map
  # At now i'am testing ClusterBundleStore
  trusted_CAs: |
    -----BEGIN CERTIFICATE-----
    LOCAL CA IF NEED
    -----END CERTIFICATE-----
    -----BEGIN CERTIFICATE-----
    LOCAL CA IF NEED
    -----END CERTIFICATE-----


  ovirt:
    vms_comment: "My K3s {{ k3s.settings.cluster_name }}"  # comment passed to Ovirt when every VM when created
    clusters:
      env1:                         # Pass OVIRT_connection_string_env1 to CI/CD vars
        insecure: false             # use ca or not
        clone: false                # clone vm or not
        disk_format: 'cow'          # [ cow | raw ] if template has cow and clone is false, raw doesn't work
        storage_domain: 'nvme'  #Target storage domain
        cluster: "Cluster01"

        # [ PEM format | or false ]
        ca: |
          -----BEGIN CERTIFICATE-----
          LOCAL CA IF NEED
          -----END CERTIFICATE-----

      env2:                         # Pass OVIRT_connection_string_env1 to CI/CD vars
        insecure: true              # use ca or not
        clone: false                # clone vm or not
        disk_format: 'cow'          # [ cow | raw ] if template has cow and clone is false, raw doesn't work
        storage_domain: 'nvme'  #Target storage domain
        cluster: "Cluster01"
        ca: false


  vmware:
    vms_comment: "My K3s cluster {{ k3s.settings.cluster_name }}"  # comment passed to Vmware when every VM created
    clusters:
      env3:                         # Pass VMWARE_connection_string_env3 to CI/CD vars
        insecure: false               # use ca or not
        datacenter: "mydc1"
        cluster: "mycluster1"
        datastore: "DatastoreNFS"    # [ '' | <name> ]  if empty using default, not tested with default caused by don't have any env for this
        folder: "K3s"                # Target folder should exists
        linked_clone: false               # If linked_clone Vmware can't resize disk, set disk_size = '' or remove option in VM
        snapshot_src: "snap1"             # If using linked_clone snapshot_src is required
        memory_reservation_lock: false    
        disk_provisioning: thin          # [ thin | thick | eagerzeroedthick ] default thick
        # [ PEM format | or false ]
        ca: |
          -----BEGIN CERTIFICATE-----
          LOCAL CA IF NEED
          -----END CERTIFICATE-----
      env4:                         # Pass VMWARE_connection_string_env3 to CI/CD vars
        insecure: true               # use ca or not
        datacenter: "mydc1"
        cluster: "mycluster1"
        datastore: "DatastoreNFS"         
        folder: "K3s_b"                # Target folder should exists
        template_folder: "Tmpl"                # Folder should exists
        linked_clone: false               # If linked_clone Vmware can't resize disk, set disk_size = '' or remove option in VM
        snapshot_src: "snap1"             # If using linked_clone snapshot_src is required
        memory_reservation_lock: false    
        disk_provisioning: thin          # [ thin | thick | eagerzeroedthick ]



  vms_settings:
    deploy_timeout: 1500        # How long wait for deploy VMS/clone, not for detach and stop (hardcoded)
    permit_root_login_ssh: false
    update_on_create: false     # This settings are passed to cloud-init, did't check if works
    disk_resize:
      filesystem: '/'  # [ /mountpoint] which filesystem should be resized if disk grow, default is / but i have prepared images with /var filesystem, global for all vms
      #filesystem: '/var'
      systemd_service_state: absent # [ present | absent] if present deploy systemd service to resize disk after reboot
    chrony:
      manage: true
      ntp_servers: [ '1.ntp.ubuntu.com', '4.ntp.ubuntu.com' ]
    timezone: "Europe/Warsaw"   # default UTC
    auto_update:   # As unattended-upgrade is disabled and dnf automatic not installed, we can define exacly time when server should be update
      state: present
      cron: "0 1 * * *"    #time should be consistent with kured time
      #cron: "0 2 * * 6"


  vms:
    k3s-demo01.internal:
      cluster: ovirt/env1   # type ovirt / connection name
      infra:
        state: "running"   # running / drained / absent / stopped     (drained works if node exists, not at first deploy)
        template_name: "k3s_ubuntu26"
        memory: "22GiB"
        cpu_cores: 8
        disk_size: '20GiB' # emtpy on not defined stays with original template disk
#        disk_size: ''   
        nic_name: enp1s0
#        nic_ip_address: "ipam"   # [ address | ipam ]  if ipam the gateway and mask are not used, should be defined in IPAM
        nic_ip_address: "192.168.1.124"
        nic_gateway: "192.168.1.1"
        nic_netmask: "255.255.255.0"
        nic_profile_name: "MY-VLAN-NAME"  #VLAN NAME vnic_profiles in Ovirt
        dns_servers:       # If exists overwrite if ipam set, if you use ipam remove this
          - "192.168.1.121"
      k3s:
        role: "server"  #server / agent


    "k3s-{{ k3s.settings.cluster_name }}02.internal":      # Can use variable in vm name
      cluster: ovirt/env1   # type ovirt / connection name
      infra:
        state: "running"
        template_name: "k3s_ol9_qcow2"
        memory: "16GiB"
        cpu_cores: 8
        disk_size: '60GiB'
        nic_name: eth0
        nic_ip_address: "ipam"  # If using ipam rest configuration is not nessesary, but it's possible to overwrite nic_profile_name and dns_servers
#        nic_ip_address: "192.168.1.125" 
#        nic_gateway: "192.168.1.1"
#        nic_netmask: "255.255.255.0"
#        nic_profile_name: "MY-VLAN-NAME"  #MY-VLAN-NAME
#        dns_servers:
#          - "192.168.1.121"
      k3s:
        role: "server"  #server / agent
        kubelet-arg:
          - "max-pods=310"
          - "eviction-hard=memory.available<2Gi"
          - "eviction-minimum-reclaim=memory.available=1Gi"
        labels:
          -  name: label21
             value: "asdaweqweqwe"
             state: absent
          -  name: label33
             value: "asdaweqweqwe"
             state: absent

    k3s-demo03.internal:
      cluster: ovirt/env1   # type ovirt / connection name
      infra:
        state: "running"
        template_name: "k3s_ubuntu26"
        memory: "16GiB"
        cpu_cores: 8
        disk_size: '22GiB'
        nic_name: enp1s0
#        nic_ip_address: "ipam"
        nic_ip_address: "192.168.1.126"
        nic_gateway: "192.168.1.1"
        nic_netmask: "255.255.255.0"
        nic_profile_name: "MY-VLAN-NAME"  #MY-VLAN-NAME
        dns_servers:
          - "192.168.1.121"
      k3s:
        role: "server"  #server / agent
        kubelet-arg:
          - "max-pods=300"
          - "eviction-hard=memory.available<2Gi"
          - "eviction-minimum-reclaim=memory.available=1Gi"


    k3s-demo04.internal:
      cluster: ovirt/env1   # type ovirt / connection name
      infra:
        state: "running"
        template_name: "k3s_ol9_qcow2"
        memory: "16GiB"
        cpu_cores: 8
        nic_name: eth0
#        nic_ip_address: "ipam"
        nic_ip_address: "192.168.1.127"
        nic_gateway: "192.168.1.1"
        nic_netmask: "255.255.255.0"
        nic_profile_name: "MY-VLAN-NAME"  #MY-VLAN-NAME
        dns_servers:
          - "192.168.1.121"
      k3s:
        role: "agent"  #server / agent
        kubelet-arg:
          - "max-pods=300"
          - "eviction-hard=memory.available<2Gi"
          - "eviction-minimum-reclaim=memory.available=1Gi"
        labels:
          -  name: label21
             value: "test33"
             state: absent
          -  name: label33
             value: "test4"
             state: absent


    k3s-demo05.internal:
      cluster: ovirt/env1   # type ovirt / connection name
      infra:
        state: "running"
        template_name: "k3s_ubuntu26"
        memory: "16GiB"
        cpu_cores: 8
        disk_size: '87GiB'
        nic_name: enp1s0   # Default on Ubuntu cloud images
#        nic_ip_address: "ipam"
        nic_ip_address: "192.168.1.128"
        nic_gateway: "192.168.1.1"
        nic_netmask: "255.255.255.0"
        nic_profile_name: "MY-VLAN-NAME"  #MY-VLAN-NAME
        dns_servers:
          - "192.168.1.121"
      k3s:
        role: "agent"  #server / agent
        kubelet-arg:
          - "max-pods=300"
          - "eviction-hard=memory.available<2Gi"
          - "eviction-minimum-reclaim=memory.available=1Gi"



    k3s-demo06.internal:
      cluster: ovirt/env1   # type ovirt / connection name
      infra:
        state: "running"
        template_name: "k3s_ol9"
        memory: "16GiB"
        disk_size: "87GiB"
        cpu_cores: 8
        nic_name: eth0   # Default on RHEL cloud images
#        nic_ip_address: "ipam"
        nic_ip_address: "192.168.1.129"
        nic_gateway: "192.168.1.1"
        nic_netmask: "255.255.255.0"
        nic_profile_name: "MY-VLAN-NAME"  #MY-VLAN-NAME
        dns_servers:
          - "192.168.1.121"
      k3s:
        role: "agent"  #server / agent
        kubelet-arg:
          - "max-pods=320"
          - "eviction-hard=memory.available<2Gi"
          - "eviction-minimum-reclaim=memory.available=1Gi"
        labels:
          -  name: label21
             value: "test"
             state: absent
          -  name: label33
             value: "test1"
             state: absent

    
    # special role for only one server to be as nfs server, if this server is
    # present we can use in type=builtin in nfs_csi, this case is for more
    # data secure and simplicity backup and maintain, just using separate vm as
    # nfs server
    k3s-nfs.internal:
      cluster: ovirt/env1   # type ovirt / connection name
      infra:
        state: "running"
        template_name: "k3s_ol9"
        memory: "16GiB"
        disk_size: "87GiB"
        cpu_cores: 8
        nic_name: eth0   # Default on RHEL cloud images
#        nic_ip_address: "ipam"
        nic_ip_address: "192.168.1.130"
        nic_gateway: "192.168.1.1"
        nic_netmask: "255.255.255.0"
        nic_profile_name: "MY-VLAN-NAME"  #MY-VLAN-NAME
        dns_servers:
          - "192.168.1.121"
      k3s:
        role: "nfs"  #server / agent /nfs 
        nfs_on_dedicated_disk: true #create dedicated disk for NFS storage in ovirt
        nfs_dir: /mynfs      # used only when using role nfs, only one nfs server for entire cluster, default path: /var/nfs if omit

```

