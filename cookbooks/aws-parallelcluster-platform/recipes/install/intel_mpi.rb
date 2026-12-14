# frozen_string_literal: true

#
# Cookbook:: aws-parallelcluster
# Recipe:: intel_mpi
#
# Copyright:: 2013-2022 Amazon.com, Inc. or its affiliates. All Rights Reserved.
#
# Licensed under the Apache License, Version 2.0 (the "License"). You may not use this file except in compliance with the
# License. A copy of the License is located at
#
# http://aws.amazon.com/apache2.0/
#
# or in the "LICENSE.txt" file accompanying this file. This file is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES
# OR CONDITIONS OF ANY KIND, express or implied. See the License for the specific language governing permissions and
# limitations under the License.

intelmpi_supported = !arm_instance?

node.default['conditions']['intel_mpi_supported'] = intelmpi_supported

# Full version from dependencies.yaml, e.g. 2021.18.0.749; it installs under its major.minor, e.g. 2021.18.
intelmpi_full_version = dependency_version('intel_mpi')
intelmpi_version = intelmpi_full_version.split('.')[0, 2].join('.')
# Shared with InSpec tests.
node.default['cluster']['intelmpi']['major_minor_version'] = intelmpi_version

node_attributes "dump node attributes"

return unless intelmpi_supported

intelmpi_installation_path = "/opt/intel/mpi/#{intelmpi_version}"
intelmpi_installer = dependency_file_name('intel_mpi')
intelmpi_installer_path = "#{node['cluster']['sources_dir']}/#{intelmpi_installer}"
intelmpi_qt_version = '6.5.3'

# Prerequisite for module install
modules 'Prerequisite: Environment modules'
directory node['cluster']['sources_dir'] do
  recursive true
end

# fetch intelmpi installer script
dependency_download 'intel_mpi' do
  destination intelmpi_installer_path
  mode '0744'
  not_if { ::File.exist?(intelmpi_installation_path.to_s) }
end

bash "install intel mpi" do
  cwd node['cluster']['sources_dir']
  code <<-INTELMPI
    set -e
    chmod +x #{intelmpi_installer}
    ./#{intelmpi_installer} --remove-extracted-files yes -a --silent --eula accept --install-dir /opt/intel
    rm -f #{intelmpi_installer}
  INTELMPI
  creates intelmpi_installation_path.to_s
end

modules 'append intel modules file dir to modules conf' do
  line "#{intelmpi_installation_path}/etc/modulefiles/"
  action :append_to_config
end

# Since 2021.19 Intel MPI no longer bundles libfabric: the installer puts it in its own component,
# /opt/intel/libfabric/<version>, with the version chosen by the Intel MPI release. The intelmpi modulefile
# loads the libfabric module, so its modulefiles dir must be in the MODULEPATH too.
modules 'append intel libfabric modules file dir to modules conf' do
  line(lazy do
    # Pick the newest version: the intelmpi modulefile requires a minimum libfabric version.
    # Version-named dirs only, so aliases such as 'latest' are ignored.
    versions = Dir.glob('/opt/intel/libfabric/*/etc/modulefiles/').map { |dir| dir.split('/')[4] }.grep(/\A\d+(\.\d+)*\z/)
    raise 'Intel libfabric modulefiles dir not found in /opt/intel/libfabric' if versions.empty?
    "/opt/intel/libfabric/#{versions.max_by { |version| Gem::Version.new(version) }}/etc/modulefiles/"
  end)
  action :append_to_config
end

intelmpi_modulefile_from = "#{intelmpi_installation_path}/etc/modulefiles/mpi"
intelmpi_modulefile_to   = "#{intelmpi_installation_path}/etc/modulefiles/intelmpi"

execute "rename intel mpi modules file name" do
  command "mv #{intelmpi_modulefile_from} #{intelmpi_modulefile_to}"
  creates intelmpi_modulefile_to.to_s
end

# Add Qt source file
template "#{intelmpi_installation_path}/qt_source_code.txt" do
  source 'intel_mpi/qt_source_code.erb'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    aws_region: node['cluster']['region'],
    aws_domain: node['cluster']['aws_domain'],
    intelmpi_qt_version: intelmpi_qt_version
  )
end
