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

KERNEL_VERSION_LOGS = ['log[kernel version before pin]', 'log[kernel version after pin]'].freeze
ORDERED_RESOURCES = [KERNEL_VERSION_LOGS[0], 'build_image_kernel[pin]', KERNEL_VERSION_LOGS[1], 'grub_cmdline[disable nouveau]', 'install_packages[build image prerequisites]'].freeze
PROXY_URL = 'http://10.0.0.109:8888'
PROXY_RUBY_BLOCK = 'ruby_block[configure proxy from install_http_proxy_address]'
PROXY_ENV_VARS = %w(http_proxy https_proxy HTTP_PROXY HTTPS_PROXY).freeze

describe 'aws-parallelcluster-entrypoints::pre_install' do
  setup_proxy_recipe = 'aws-parallelcluster-shared::setup_proxy'
  os_type_name = 'Validate OS type specified by the user is the same as the OS identified by Ohai'

  before do
    KERNEL_VERSION_LOGS.each { |log| stubs_for_resource(log) { |res| allow(res).to receive_shell_out('uname', '-a') } }
    @included_recipes = []
    allow_any_instance_of(Chef::Recipe).to receive(:include_recipe).with(setup_proxy_recipe) do
      @included_recipes << setup_proxy_recipe
    end
  end

  for_all_oses do |platform, version|
    context "on #{platform}#{version}" do
      { PROXY_URL => true, nil => false }.each do |proxy_url, proxy_set|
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

          it 'logs the kernel version around the pin, then disables nouveau and installs the prerequisites, in this order' do
            expect(chef_run).to pin_build_image_kernel('pin')
            expect(chef_run).to append_grub_cmdline('disable nouveau').with(arguments: %w(rd.driver.blacklist=nouveau nouveau.modeset=0))
            expect(chef_run).to install_build_image_prerequisites_install_packages('build image prerequisites')
            KERNEL_VERSION_LOGS.each { |log| expect(chef_run).to write_log(log[/\[(.*)\]/, 1]) }
            expect(chef_run.resource_collection.map(&:to_s) & ORDERED_RESOURCES).to eq(ORDERED_RESOURCES)
          end
        end
      end
    end
  end
end

# setup_proxy is not stubbed here: its proxy must apply to the package and download resources of the same converge
describe 'aws-parallelcluster-entrypoints::pre_install' do
  before(:each) do
    PROXY_ENV_VARS.each { |var| ENV.delete(var) }
    # On Ubuntu, setup_proxy also configures snapd when its socket exists, e.g. on the CI runner
    allow(::File).to receive(:exist?).and_call_original
    allow(::File).to receive(:exist?).with('/run/snapd.socket').and_return(false)
  end
  after(:each) { PROXY_ENV_VARS.each { |var| ENV.delete(var) } }

  for_all_oses do |platform, version|
    context "on #{platform}#{version} with install_http_proxy_address, setup_proxy not stubbed" do
      let(:chef_run) do
        runner(platform: platform, version: version) do |node|
          node.override['cluster']['install_http_proxy_address'] = PROXY_URL
        end.converge(described_recipe)
      end

      it 'sets the proxy in the environment of the Chef run before the resources installing packages' do
        resources = chef_run.resource_collection.map(&:to_s)
        expect(resources.index(PROXY_RUBY_BLOCK)).to be < resources.index(ORDERED_RESOURCES.first)

        chef_run.find_resource(:ruby_block, 'configure proxy from install_http_proxy_address').block.call
        PROXY_ENV_VARS.each { |var| expect(ENV[var]).to eq(PROXY_URL) }
      end
    end
  end
end
