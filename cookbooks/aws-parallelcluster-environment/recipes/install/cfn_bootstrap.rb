# frozen_string_literal: true

# Copyright:: 2013-2023 Amazon.com, Inc. or its affiliates. All Rights Reserved.
#
# Licensed under the Apache License, Version 2.0 (the "License"). You may not use this file except in compliance with the
# License. A copy of the License is located at
#
# http://aws.amazon.com/apache2.0/
#
# or in the "LICENSE.txt" file accompanying this file. This file is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES
# OR CONDITIONS OF ANY KIND, express or implied. See the License for the specific language governing permissions and
# limitations under the License.

# TODO: find a way to make this code work on ubi8
virtualenv_name = 'cfn_bootstrap_virtualenv'
pyenv_root = node['cluster']['system_pyenv_root']
# FIXME: Python Version cfn_bootstrap_virtualenv due to a bug with cfn-hup
python_version = node['cluster']['python-version']
virtualenv_path = "#{pyenv_root}/versions/#{python_version}/envs/#{virtualenv_name}"

node.default['cluster']['cfn_bootstrap_virtualenv_path'] = virtualenv_path
node_attributes "dump node attributes"

return if redhat_on_docker?

install_pyenv 'pyenv for cfn_bootstrap' do
  python_version python_version
end

activate_virtual_env virtualenv_name do
  pyenv_path virtualenv_path
  python_version python_version
  not_if { ::File.exist?("#{virtualenv_path}/bin/activate") }
end

# Wheel bundle built from the hash-locked requirements in dependencies.yaml (pypi_cfn).
dependency_download 'pypi_cfn' do
  destination "#{node['cluster']['base_dir']}/cfn-dependencies.tgz"
end

bash 'pip install cfn dependencies from S3' do
  user 'root'
  group 'root'
  cwd "#{node['cluster']['base_dir']}"
  code <<-REQ
    set -e
    mkdir -p cfn-dependencies
    tar xzf cfn-dependencies.tgz -C cfn-dependencies --strip-components 1
    cd cfn-dependencies
    #{virtualenv_path}/bin/pip install * -f ./ --no-index
  REQ
end

# From dependencies.yaml (the cloudformation-examples bucket); China and isolated regions use their copy of the same file.
cfnbootstrap_package = dependency_file_name('cfn_bootstrap')
region = node['cluster']['region']
regional_bucket = if region.start_with?('cn-')
                    's3.cn-north-1.amazonaws.com.cn/cn-north-1-aws-parallelcluster'
                  elsif region.start_with?("us-iso")
                    "s3.#{aws_region}.#{aws_domain}"
                  end

cfnbootstrap_file = dependency_file('cfn_bootstrap')
if regional_bucket
  cfnbootstrap_file = cfnbootstrap_file.merge('download_url' => "https://#{regional_bucket}/cloudformation-examples/#{cfnbootstrap_package}")
end

dependency_download 'cfn_bootstrap' do
  file_record cfnbootstrap_file
  destination "#{node['cluster']['exec_tmp_dir']}/#{cfnbootstrap_package}"
end

# The dependencies come from the pre-built bundle, so no build isolation is needed.
command = "#{virtualenv_path}/bin/pip install #{cfnbootstrap_package} --no-build-isolation"

bash "Install CloudFormation helpers from #{cfnbootstrap_package}" do
  user 'root'
  group 'root'
  cwd node['cluster']['exec_tmp_dir']
  code command
  creates "#{virtualenv_path}/bin/cfn-hup"
end

# Add cfn_bootstrap virtualenv to a profile to be used only for cookbook
template "#{node['cluster']['etc_dir']}/pcluster_cookbook_environment.sh" do
  source "cfn_bootstrap/pcluster_cookbook_environment.sh.erb"
  owner 'root'
  group 'root'
  mode '0644'
  variables(cfn_bootstrap_virtualenv_path: virtualenv_path)
end

directory node['cluster']['scripts_dir'] do
  recursive true
end

# Add cfn-hup runner
template "#{node['cluster']['scripts_dir']}/cfn-hup-runner.sh" do
  source "cfn_hup_configuration/cfn-hup-runner.sh.erb"
  owner 'root'
  group 'root'
  mode '0744'
  variables(cfn_bootstrap_virtualenv_path: virtualenv_path,
            node_bootstrap_timeout: node['cluster']['compute_node_bootstrap_timeout'] || node['cluster']['Timeout'])
end
