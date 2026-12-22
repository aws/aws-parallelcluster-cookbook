# frozen_string_literal: true

# Copyright:: 2024 Amazon.com, Inc. and its affiliates. All Rights Reserved.
#
# Licensed under the Apache License, Version 2.0 (the "License"). You may not use this file except in compliance with the
# License. A copy of the License is located at
#
# http://aws.amazon.com/apache2.0/
#
# or in the "LICENSE.txt" file accompanying this file. This file is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES
# OR CONDITIONS OF ANY KIND, express or implied. See the License for the specific language governing permissions and
# limitations under the License.

require 'spec_helper'

describe 'aws-parallelcluster-slurm::finalize_compute' do
  for_all_oses do |platform, version|
    node_type = "ComputeFleet"
    aws_cli_bin = "/usr/local/bin/aws"
    cluster_name = "MOCK_CLUSTER_NAME"
    region = "MOCK_REGION"
    instance_id = "MOCK_INSTANCE_ID"
    cluster_config_version = "MOCK_CLUSTER_CONFIG_VERSION"
    time_now = "2024-01-16T15:30:45.000+00:00"

    context "on #{platform}#{version}" do
      cached(:chef_run) do
        runner = runner(platform: platform, version: version) do |node|
          allow_any_instance_of(Object).to receive(:are_mount_or_unmount_required?).and_return(false)
          allow_any_instance_of(Object).to receive(:dig).and_return(true)
          allow_any_instance_of(Object).to receive(:is_static_node?).and_return(false)
          allow(Time).to receive(:now).and_return(Time.parse(time_now))
          RSpec::Mocks.configuration.allow_message_expectations_on_nil = true

          node.override['cluster']['node_type'] = node_type
          node.override['cluster']['cluster_name'] = cluster_name
          node.override['cluster']['region'] = region
          node.override['ec2']['instance_id'] = instance_id
          node.override['cluster']['cluster_config_version'] = cluster_config_version
        end
        runner.converge(described_recipe)
      end

      status = "DEPLOYED_BOOTSTRAP"
      it "saves the cluster config version to dynamodb with status #{status}" do
        expected_command = "#{aws_cli_bin} dynamodb put-item" \
          " --table-name parallelcluster-#{cluster_name}"\
          " --item '{\"Id\": {\"S\": \"CLUSTER_CONFIG.#{instance_id}\"}, \"Data\": {\"M\": {\"cluster_config_version\": {\"S\": \"#{cluster_config_version}\"}, \"status\": {\"S\": \"#{status}\"}, \"node_type\": {\"S\": \"#{node_type}\"}, \"lastUpdateTime\": {\"S\": \"#{time_now}\"}}}}'" \
          " --region #{region}"
        is_expected.to run_execute("Save cluster config version to DynamoDB").with(
          command: expected_command,
          retries: 3,
          retry_delay: 5
        )
      end

      context "when the node is static" do
        cached(:chef_run) do
          runner = runner(platform: platform, version: version) do |node|
            allow_any_instance_of(Object).to receive(:are_mount_or_unmount_required?).and_return(false)
            allow_any_instance_of(Object).to receive(:dig).and_return(true)
            allow_any_instance_of(Object).to receive(:is_static_node?).and_return(true)
            RSpec::Mocks.configuration.allow_message_expectations_on_nil = true

            node.override['cluster']['node_type'] = node_type
            node.override['cluster']['cluster_name'] = cluster_name
            node.override['cluster']['region'] = region
            node.override['ec2']['instance_id'] = instance_id
            node.override['cluster']['cluster_config_version'] = cluster_config_version
            node.override['cluster']['slurm']['install_dir'] = '/opt/slurm'
            # The ruby_block that sets the node name does not run in ChefSpec
            node.run_state['slurm_compute_nodename'] = 'queue1-st-compute1-1'
          end
          runner.converge(described_recipe)
        end

        it 'resumes the node passing the node name as a single argument' do
          is_expected.to run_execute('resume_node').with(
            command: ['/opt/slurm/bin/scontrol', 'update', 'nodename=queue1-st-compute1-1', 'state=resume', 'reason=Node start up']
          )
        end
      end

      context "when interaction with ddb is disabled during kitchen tests" do
        cached(:chef_run) do
          runner = runner(platform: platform, version: version) do |node|
            allow_any_instance_of(Object).to receive(:are_mount_or_unmount_required?).and_return(false)
            allow_any_instance_of(Object).to receive(:dig).and_return(true)
            allow_any_instance_of(Object).to receive(:is_static_node?).and_return(false)
            RSpec::Mocks.configuration.allow_message_expectations_on_nil = true

            node.override['kitchen'] = true
            node.override['interact_with_ddb'] = false
          end
          runner.converge(described_recipe)
        end
        cached(:node) { chef_run.node }

        it 'does not saves the cluster config version to dynamodb' do
          is_expected.not_to run_execute("Save cluster config version to DynamoDB")
        end
      end
    end
  end
end
