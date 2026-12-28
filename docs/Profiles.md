
## Profiles

### Example profile

```yaml
deploy_profile:
  k3s_version: "v1.33.0+k3s1" # when k3s is already installed, do upgrade via upgrade_plans

  cluster_cidr: "100.64.0.0/16"    # CGNAT Pool to avoid conflicts with existing networks
  cluster_cidr_node_mask: 22  # How big network per node  [ bgp | l2 ]
  service_cidr: "100.65.0.0/16"  # Internal service network, CGNAT too
  custom_ca_bundle_name: "custom-root-ca"   # Create ClusterBundleStore as this name

  kube_vip_version: 1.1.2
  #system_upgrade_controller_version: 0.18.0  # Changed for helm repo
  system_upgrade_chart_version: 0.2.13

  metallb_chart_version: 0.15.3

  cert_manager_chart_version: 1.20.2
  external_secrets_chart_version: 2.5.0
  external_dns_chart_version: 1.22.0

  # From version 1.37 k3s has built in gateway crds
  # gateway_api_ver: 1.7.1
  # gateway_api_crds_url: "https://github.com/kubernetes-sigs/gateway-api/releases/download/v{{ deploy_profile.gateway_api_ver }}/standard-install.yaml"   # But without cookie sticky, so we have to use traefik definitions
  # gateway_api_deploy_custom_crds: false  # default false

  traefik_chart_version: 41.4.0

  flux:
    operator_chart_version: 0.58.0
    operator_flux_version: 2.9.2

  fluentbit_version: 5.1.2

  #ovirt_csi_chart_version: 4.21.0
  ovirt_csi_chart_version: 4.21.1
  ovirt_csi_pvc_description_chart_version: 0.1.1

  vmware_csi_chart_version: 3.7.6
  nfs_csi_chart_version: 4.13.2

  k8up_chart_version: 4.9.0

  velero: 
    chart_version: 12.2.4
    tag: 1.19.0-rc.1        # in default version 1.18.4 doesn't support --existing-volume-data-policy, in future should be remove if version > 1.19 will be default
    plugins_version:
      aws: 1.14.3

  kured_chart_version: 6.0.0
  

  k9s_version: 0.50.18
  helm_version: 4.3.1

  #calico: not finished
  calico_chart_version: 3.32.0

  #cilium: not finished
  cilium:
    chart_version: 1.20.2
    cli_version: 0.20.1

```