require 'spec_helper'

describe 'aws-parallelcluster-environment::nfs_client_firewall' do
  for_all_oses do |platform, version|
    context "on #{platform}#{version}" do
      %w(HeadNode ComputeFleet LoginNode).each do |node_type|
        context "on #{node_type}" do
          cached(:chef_run) do
            runner = runner(platform: platform, version: version) do |node|
              node.override['cluster']['node_type'] = node_type
            end
            runner.converge(described_recipe)
          end
          cached(:node) { chef_run.node }
          cached(:script) { "#{node['cluster']['scripts_dir']}/nfs-client-firewall.sh" }

          it 'creates the script that configures the rules' do
            is_expected.to create_template(script).with(
              source: 'nfs_client_firewall/nfs-client-firewall.sh.erb',
              owner: 'root',
              group: 'root',
              mode: '0744'
            )
          end

          it 'writes rules for the NFS port, for non-root users only' do
            is_expected.to render_file(script)
              .with_content('NON_ROOT_UIDS="1-4294967294"')
              .with_content('-p tcp --dport "${NFS_PORT}" -m owner --uid-owner "${NON_ROOT_UIDS}"')
              .with_content('configure_chain ip6tables')
          end

          it 'creates the systemd unit that runs at every boot' do
            is_expected.to create_template('/etc/systemd/system/parallelcluster-nfs-client-firewall.service').with(
              source: 'nfs_client_firewall/parallelcluster-nfs-client-firewall.service.erb',
              variables: { script: script }
            )
            is_expected.to render_file('/etc/systemd/system/parallelcluster-nfs-client-firewall.service')
              .with_content('Before=parallelcluster-iptables.service')
              .with_content("ExecStart=#{script}")
          end

          it 'enables and starts the service' do
            is_expected.to enable_service('parallelcluster-nfs-client-firewall')
            is_expected.to start_service('parallelcluster-nfs-client-firewall')
          end
        end
      end

      context 'when disabled' do
        cached(:chef_run) do
          runner = runner(platform: platform, version: version) do |node|
            node.override['cluster']['nfs_client_firewall']['enabled'] = 'false'
          end
          runner.converge(described_recipe)
        end

        it 'does not configure the rules' do
          is_expected.not_to enable_service('parallelcluster-nfs-client-firewall')
          is_expected.not_to create_template('/etc/systemd/system/parallelcluster-nfs-client-firewall.service')
        end
      end
    end
  end
end
