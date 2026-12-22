require 'spec_helper'

describe 'aws-parallelcluster-platform::config_update_trigger' do
  for_all_oses do |platform, version|
    context "on #{platform}#{version}" do
      context 'when HeadNode' do
        cached(:chef_run) do
          runner = runner(platform: platform, version: version) do |node|
            node.override['cluster']['node_type'] = 'HeadNode'
          end
          runner.converge(described_recipe)
        end
        cached(:node) { chef_run.node }

        it 'creates the empty shared update trigger file owned by root' do
          is_expected.to create_file_if_missing(node['cluster']['update']['trigger_file'])
            .with(content: '')
            .with(owner: 'root')
            .with(group: 'root')
            .with(mode: '0644')
        end
      end

      %w(ComputeFleet LoginNode).each do |node_type|
        context "when #{node_type}" do
          cached(:chef_run) do
            runner = runner(platform: platform, version: version) do |node|
              node.override['cluster']['node_type'] = node_type
            end
            runner.converge(described_recipe)
          end
          cached(:node) { chef_run.node }

          it 'does not create the shared update trigger file' do
            is_expected.not_to create_file_if_missing(node['cluster']['update']['trigger_file'])
          end
        end
      end
    end
  end
end
