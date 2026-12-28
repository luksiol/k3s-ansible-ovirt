## Environment variables

### Example variables

With all possible options

```
#This envs is for CI/CD

# username to login into machine, cloud-init creates this CI/CD TYPE = VARIABLE MASKED (base64)
# <login> : <sha512_hashed_base64_pass> : <base64_ssh_pub_key>, in this example id_ed25519 is used, username = test and password = test
vm_user=test:JDYkMUJZU2VsUVJSdm56Zmc1TSQudlpnci9vNVAvSGtNZ0YuYTFNcWdMNjgvdlpmekZPNHc1Z3k0UzRheEh3ZVZ3N01VLlVOYzlCVS81STd3dHhLUmhRcVh0SHZDOURGaXNKVkpLb3YyLg==:c3NoLWVkMjU1MTkgQUFBQUMzTnphQzFsWkRJMU5URTVBQUFBSU80ZENlVENKRE9VWWhwWW5BbFpaUFNhZm1XRG01YTVBbUFIZzBnMWpDSGYgbHVjZ2Z4QGxhcHRvcGx1a3Npb2wK

#  <sha512_hashed_base64_pass> : <base64_ssh_pub_key>, PermitRootLogin settings is in the deploy config.yaml
vm_root=JDYkV1lhWGhMMllseTBkajNSTiQ5NVBKczRQRS5aMWd1c0ZNOTlCeDFlYWxsNEpUY0JqY1JTYWtYTTZyWldRLkZVNG1iWjBTOVhXYy40RHZIWUx3SUpJWWJocG0vWVN3WUlpMUV1TU4wMQ==:c3NoLWVkMjU1MTkgQUFBQUMzTnphQzFsWkRJMU5URTVBQUFBSUdKOVZ1WHIvdElOdHc1OGxsQ2pQRDRzNVZzVjdWdys2TFNwUGUwOEZDSEsgbHVjZ2Z4QHVidW50dWx1a3Npb2wK

ansible_ssh_priv_key_BASE64=LS0tLS1CRUdJTiBPUEVOU1NIIFBSSVZBVEUgS0VZLS0tLS0KYjNCbGJuTnphQzFyWlhrdGRqRUFBQUFBQkc1dmJtVUFBQUFFYm05dVpRQUFBQUFBQUFBQkFBQUFNd0FBQUF0emMyZ3RaVwpReU5UVXhPUUFBQUNBVUNZOER1ZHJ3SngxZDMwSXBzOFBTOHVzYVdWTlY5c3hDT0NNcGRESS9OQUFBQUpnRHdpdzlBOElzClBRQUFBQXR6YzJndFpXUXlOVFV4T1FBQUFDQVVDWThEdWRyd0p4MWQzMElwczhQUzh1c2FXVk5WOXN4Q09DTXBkREkvTkEKQUFBRUNWaDZhb1RtempwL3BvdTJyZG12Q2FaSisyTGxkaHo5bGtNRW0vOUZXekhCUUpqd081MnZBbkhWM2ZRaW16dzlMeQo2eHBaVTFYMnpFSTRJeWwwTWo4MEFBQUFGR3gxWTJkbWVFQjFZblZ1ZEhWc2RXdHphVzlzQVE9PQotLS0tLUVORCBPUEVOU1NIIFBSSVZBVEUgS0VZLS0tLS0K
ansible_ssh_pub_key_BASE64=c3NoLWVkMjU1MTkgQUFBQUMzTnphQzFsWkRJMU5URTVBQUFBSUJRSmp3TzUydkFuSFYzZlFpbXp3OUx5NnhwWlUxWDJ6RUk0SXlsME1qODAgbHVjZ2Z4QHVidW50dWx1a3Npb2wK


#Flux repos token, repo list in deploy config
FLUX_repo_token_main=k3s-deploy:gldt-yyKxP4wzeFc4df_gbMsj
FLUX_repo_sshkey_main4=-----BEGIN OPENSSH PRIVATE KEY-----\___privkey__==\n-----END OPENSSH PRIVATE KEY-----
FLUX_repo_sshhost_main4=github.com ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl


FLUX_repo_sops_main=AGE-SECRET-KEY-1YGLW6H74HVA3EJ82DYYGJ7G5KPYGD2PP6HL4XJQ3XSLHASR0HHUSQNS8DV\nAGE-SECRET-KEY-1FZQLMC8XX0QY53AVYK0PGG8HTTDKV5K43LAR2XHK2M0YCQ9QS7RQ046JFP

#Flux clientSecret if using oauth2
flux_oauth2_secret=eEvp5TQ2iXBvZcea4X8afvOOYh5grtL1


#ESO openbao role secret, CI/CD TYPE = VARIABLE MASKED
openbao_role_secret=f0c069bf-d26c-90d5-0bf9-b7bcc39b89a8:3e595b49-ad03-83b7-ae87-82c2e5cbe2d8

#Connection for ovirt manager, CI/CD TYPE = VARIABLE MASKED
#Can multiple ovirt cluster eg: OVIRT_connection_env2 env3 etc
#So we can migrate nodes without import/cloning etc
OVIRT_connection_env1=https://admin%40internal:admin@ovirtenv1.internal/ovirt-engine/api
OVIRT_connection_env2=https://admin%40internal:admin@ovirtenv2.internal/ovirt-engine/api


#Connection for vmware, CI/CD TYPE = VARIABLE MASKED
VMWARE_connection_env3=https://Administrator%40vsphere.local:ExamplePass%40456@vcenter1.home.lab
VMWARE_connection_env4=https://Administrator%40vsphere.local:ExamplePass%40456@vcenter2.home.lab


#List of custom registries in format REGISTRY_<name>, can be multiple, CI/CD TYPE = VARIABLE MASKED
REGISTRY_harborlocal=robot$k3s:zpAzoJwqLgfh1QkcMYdVbcv2Hj83OHDx@harbor.internal

#ESO secrets for local kubertnetes provider, crt,key,ca, by name SECRET_<name>, can me multiple secrets, format like Kubernetes Secret
# CI/CD TYPE = FILE MASKED
SECRET_ESO_mydomain_internal=/secrets/SECRET_mydomain_internal.secret

# For ExternalDNS or ACME   <keyname>:<alg>:<secret>
DNS_tsig_mydns1=testkey:HMAC-SHA256:9LYAXPXXnBuP1vxT9Vh12uzF90X8vrrbphQR6jixtoY=
DNS_tsig_mydns2=externaldns1:hmac-sha512:KEIJThRYFCuzpckFUiYtLACWC0fiX5vbOAyNfdspSYqP1DH1mP4u2sCviUhzNDNBgNsNl1UELb2x5ghb4i0aYA==
DNS_tsig_mydns3=externaldns2:hmac-sha512:DDszAxYgWwHkm1ZGAHUWKXUDbCziz76VB0SecaUq2EOqkjASqTMwS6bvN3frEcyDS2QE/f4skXhLPLTj28OM7Q==

# For Velero backup
backup_s3_key=GK75de3f053cb925adb75fc3c8:8b4001e07ee030827b316efaf40db96abc8b089d994c6cafea9778d4f3504ba4
backup_repo_pass=n2YQmcevB3FilwmTFkPr4npL+CS+zweTTg2JMsko3vRzRpLXBjxIdabWIkn3OMQW

# For IPAM
phpipam_token=-kktxqM0u8TOwwPFikyH2c8CoE_EIXjp
```

