require 'spec_helper'

describe 'aws-parallelcluster-environment::efs' do
  for_all_oses do |platform, version|
    context "on #{platform}#{version}" do
      cached(:chef_run) do
        runner = runner(
          platform: platform, version: version
        ) do |node|
          node.override['cluster']['fsx_fs_ids'] = "lustre_id_1,lustre_id_2"
        end
        runner.converge(described_recipe)
      end
      cached(:node) { chef_run.node }

      describe 'call efs for mounting' do
        it { is_expected.to mount_efs('mount efs') }
      end
    end

    context "on #{platform}#{version} with the internal shared storage and /home on EFS" do
      cached(:chef_run) do
        runner = runner(platform: platform, version: version, step_into: ['efs']) do |node|
          node.override['cluster']['node_type'] = 'HeadNode'
          node.override['cluster']['efs_shared_dirs'] = '/opt/parallelcluster/init_shared,/home,/efs'
          node.override['cluster']['efs_fs_ids'] = 'fs-init,fs-home,fs-efs'
          node.override['cluster']['efs_encryption_in_transits'] = 'false,false,false'
          node.override['cluster']['efs_iam_authorizations'] = 'false,false,false'
          node.override['cluster']['efs_access_point_ids'] = 'none,none,none'
          node.override['cluster']['efs_mount_dir_permissions'] = 'DEFAULT,DEFAULT,0750'
        end
        runner.converge(described_recipe)
      end

      before do
        stub_command("mount | grep ' /efs '").and_return(false)
      end

      it 'mounts only the storage not mounted yet, with its permissions' do
        is_expected.to mount_efs('mount efs').with(shared_dir_array: %w(/efs), efs_fs_id_array: %w(fs-efs), mode_array: %w(0750))
      end

      it 'does not change the permissions of /home' do
        is_expected.not_to create_directory('change permissions for /home')
      end
    end
  end
end
