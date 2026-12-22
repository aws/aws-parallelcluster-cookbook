default['cluster']['stack_name'] = nil

default['cluster']['proxy'] = 'NONE'

# For performance, set NFS threads to min(256, max(8, num_cores * 4))
default['cluster']['nfs']['threads'] = [[node['cpu']['cores'].to_i * 4, 8].max, 256].min

# Enforce NFSv4-only on the ParallelCluster-managed NFS server.
default['nfs']['v4'] = 'yes'
default['nfs']['v3'] = 'no'
default['nfs']['v2'] = 'no'
# Use 4045 as the lockd port to change the default 32768 from nfs third party cookbook
default['nfs']['port']['lockd'] = 4045

# Kernel release version used to select Lustre version
# This is a mechanism used to mock kernel release on docker system-tests, see kitchen.docker.yml:
# when kernel_release is defined, it will be used, otherwise the release version will be taken from ohai.
default['cluster']['kernel_release'] = node['kernel']['release'] unless default['cluster'].key?('kernel_release')

# CloudWatch
default['cluster']['log_group_name'] = "NONE"

# IMDS
default['cluster']['head_node_imds_secured'] = 'true'
default['cluster']['head_node_imds_allowed_users'] = ['root', node['cluster']['cluster_admin_user'], node['cluster']['cluster_user'] ]
default['cluster']['head_node_imds_allowed_users'].append('dcv') if (node['cluster']['dcv_enabled'] == 'head_node' || node['cluster']['dcv_enabled'] == 'login_node') && dcv_installed?

# NFS client network rules: only root and the kernel connect to the NFS port
default['cluster']['nfs_client_firewall']['enabled'] = 'true'

# ParallelCluster internal variables to configure active directory service
default['cluster']["directory_service"]["domain_name"] = nil
default['cluster']["directory_service"]["domain_addr"] = nil
default['cluster']["directory_service"]["password_secret_arn"] = nil
default['cluster']["directory_service"]["domain_read_only_user"] = nil
default['cluster']["directory_service"]["ldap_tls_ca_cert"] = nil
default['cluster']["directory_service"]["ldap_tls_req_cert"] = nil
default['cluster']["directory_service"]["ldap_access_filter"] = nil
default['cluster']["directory_service"]["generate_ssh_keys_for_users"] = nil
default['cluster']['directory_service']['additional_sssd_configs'] = nil
default['cluster']['directory_service']['disabled_on_compute_nodes'] = nil

# Other ParallelCluster internal variables
default['cluster']['volume'] = ''
default['cluster']['volume_fs_type'] = 'ext4'
default['cluster']['efs_shared_dirs'] = '/shared'
default['cluster']['efs_fs_ids'] = ''
default['cluster']['efs_encryption_in_transits'] = ''
default['cluster']['efs_iam_authorizations'] = ''
default['cluster']['efs_access_point_ids'] = ''
default['cluster']['fsx_shared_dirs'] = ''
default['cluster']['fsx_fs_ids'] = ''
default['cluster']['fsx_dns_names'] = ''
default['cluster']['fsx_mount_names'] = ''
default['cluster']['fsx_fs_types'] = ''
default['cluster']['fsx_volume_junction_paths'] = ''
default['cluster']['raid_type'] = ''
default['cluster']['raid_vol_ids'] = ''
default['cluster']['raid_shared_dir'] = ''
# Permissions of the mount directories, one value per shared storage, see libraries/mount_dir_permissions.rb
default['cluster']['ebs_mount_dir_permissions'] = ''
default['cluster']['efs_mount_dir_permissions'] = ''
default['cluster']['fsx_mount_dir_permissions'] = ''
default['cluster']['raid_mount_dir_permissions'] = ''
default['cluster']['ephemeral_dir'] = '/scratch'

default['cluster']['scheduler_slots'] = 'vcpus'
default['cluster']['scheduler_queue_name'] = nil

default['cluster']['head_node_home_path'] = '/home'
default['cluster']['shared_dir_compute'] = node['cluster']['shared_dir']
default['cluster']['shared_dir_head'] = node['cluster']['shared_dir']
default['cluster']['shared_dir_login'] = node['cluster']['shared_dir_login_nodes']
default['cluster']['shared_login_nodes_keys_sync_file'] = "#{node['cluster']['shared_dir_login_nodes']}/.login_nodes_keys_sync_file"
# Since this is a shared directory, it needs to be defined here first instead of in the dependent cookbook for slurm
default['cluster']['slurm']['install_dir'] = '/opt/slurm'

default['cluster']['internal_shared_dirs'] = if x86_instance?
                                               [node['cluster']['shared_dir'], node['cluster']['shared_dir_login_nodes'], node['cluster']['slurm']['install_dir'], "/opt/intel"]
                                             else
                                               [node['cluster']['shared_dir'], node['cluster']['shared_dir_login_nodes'], node['cluster']['slurm']['install_dir']]
                                             end

default['cluster']['internal_initial_shared_dir'] = "#{node['cluster']['base_dir']}/init_shared"

default['cluster']['head_node_private_ip'] = nil

default['cluster']['efa']['version'] = '1.52.0'
default['cluster']['efa']['sha256'] = 'e44af72a7916c0f2820393985d45ce9f791598a37c3b19d0dcdea7a22981b569'

# efs-utils version: repos track the newest release within this major; ADC (us-iso)
# builds this exact version from the S3 source tarball.
# RHEL in ADC is pinned to 3.1.3, because it is the latest version that builds with Rust 1.91.1 (3.2.0+ need 1.94.1+),
# shipped in the latest RHEL AMIs in ADC.
default['cluster']['efs']['version'] =
  platform?('redhat') && node['cluster']['region'].start_with?('us-iso') ? '3.1.3' : '3.4.0'
# DevSetting: skip installing amazon-efs-utils entirely.
default['cluster']['efs']['skip_install'] = false

default['cluster']['cfn_bootstrap']['version'] = '2.0-40'

# TODO: Move to platform cookbook
default['cluster']['spack_shared_dir'] = "#{node['cluster']['shared_dir']}/spack"
default['cluster']['spack']['version'] = '0.20.2'
default['cluster']['spack']['sha256'] = '62f87ab6ca332118f2812a255edcf4be4977623d067b9396251ce8c44b158e49'

default['cluster']['lustre']['enabled'] = 'yes'
