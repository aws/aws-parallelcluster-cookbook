# frozen_string_literal: true

# Copyright:: 2026 Amazon.com, Inc. and its affiliates. All Rights Reserved.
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

describe 'aws-parallelcluster-entrypoints::pre_install' do
  setup_proxy_recipe = 'aws-parallelcluster-shared::setup_proxy'
  os_type_name = 'Validate OS type specified by the user is the same as the OS identified by Ohai'

  before do
    @included_recipes = []
    allow_any_instance_of(Chef::Recipe).to receive(:include_recipe).with(setup_proxy_recipe) do
      @included_recipes << setup_proxy_recipe
    end
  end

  for_all_oses do |platform, version|
    context "on #{platform}#{version}" do
      { 'http://10.0.0.109:8888' => true, nil => false }.each do |proxy_url, proxy_set|
        context "when install_http_proxy_address is #{proxy_set ? 'set' : 'not set'}" do
          let(:chef_run) do
            runner(platform: platform, version: version) do |node|
              node.override['cluster']['install_http_proxy_address'] = proxy_url unless proxy_url.nil?
            end.converge(described_recipe)
          end

          it 'validates the OS type' do
            expect(chef_run).to validate_os_type(os_type_name)
          end

          it "#{proxy_set ? 'includes' : 'does not include'} setup_proxy" do
            chef_run
            expect(@included_recipes).to eq(proxy_set ? [setup_proxy_recipe] : [])
          end

          it 'installs no packages' do
            expect(chef_run.find_resources(:package)).to be_empty
          end
        end
      end
    end
  end
end
