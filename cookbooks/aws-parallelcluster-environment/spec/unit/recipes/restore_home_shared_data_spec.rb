require 'spec_helper'

describe 'aws-parallelcluster-environment::restore_home_shared_data' do
  for_all_oses do |platform, version|
    context "on #{platform}#{version}" do
      cached(:exec_tmp_dir) { '/FAKE_EXEC_TMP_DIR' }

      context 'on the head node' do
        cached(:chef_run) do
          runner = runner(platform: platform, version: version) do |node|
            node.override['cluster']['node_type'] = 'HeadNode'
            node.override['cluster']['exec_tmp_dir'] = exec_tmp_dir
          end
          runner.converge(described_recipe)
        end

        it 'refreshes the attributes of /home before copying them to the backup directory' do
          code = chef_run.find_resource(:bash, 'Restore /home').code
          expect(code).to include('ls /home > /dev/null')
          expect(code.index('ls /home > /dev/null')).to be < code.index('chmod --reference=/home')
          expect(code).to include("chmod --reference=/home #{exec_tmp_dir}/home")
          expect(code).to include("chown --reference=/home #{exec_tmp_dir}/home")
          expect(code).to include("rsync -a --ignore-existing #{exec_tmp_dir}/home/ /home")
          expect(code).to include("diff -r #{exec_tmp_dir}/home/ /home")
        end
      end

      %w(ComputeFleet LoginNode).each do |node_type|
        context "on a #{node_type}" do
          cached(:chef_run) do
            runner = runner(platform: platform, version: version) do |node|
              node.override['cluster']['node_type'] = node_type
              node.override['cluster']['exec_tmp_dir'] = exec_tmp_dir
            end
            runner.converge(described_recipe)
          end

          it 'does not restore /home' do
            is_expected.not_to run_bash('Restore /home')
          end
        end
      end
    end
  end
end
