# Copyright:: 2023 Amazon.com, Inc. or its affiliates. All Rights Reserved.
#
# Licensed under the Apache License, Version 2.0 (the "License").
# You may not use this file except in compliance with the License. A copy of the License is located at
#
# http://aws.amazon.com/apache2.0/
#
# or in the "LICENSE.txt" file accompanying this file.
# This file is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, express or implied.
# See the License for the specific language governing permissions and limitations under the License.

control 'tag:install_intel_mpi_modules_file_dir_is_appended_to_modules_conf' do
  title "intel_mpi should be installed with the corresponding environment-modules"

  # Intel MPI is installed on x86 only. Skip compute and login nodes, which mount /opt/intel from the head node
  # (an empty drive in kitchen tests). Do not depend on install-time node['conditions'] or on node_type == 'HeadNode':
  # neither holds both in the build-image test phase and in config kitchen tests, so the control would never run.
  only_if { !os_properties.arm? && !instance.compute_node? && !instance.login_node? }

  # The major_minor_version set by the install recipe is missing from the attributes dumped at config time,
  # so derive it from the dependencies.yaml entry, which is a default attribute in every phase.
  intelmpi_major_minor_version = node['cluster']['intel_mpi']['version'].split('.')[0, 2].join('.')

  modules_home = os_properties.ubuntu? ? "/usr/share/modules" : "/usr/share/Modules"
  modulepath_config_file = (os_properties.redhat? || os_properties.rocky? || os_properties.alinux2023?) ? '/etc/environment-modules/modulespath' : "#{modules_home}/init/.modulespath"

  describe file(modulepath_config_file) do
    it { should exist }
    its('content') { should match %r{/opt/intel/mpi/#{intelmpi_major_minor_version}/etc/modulefiles/} }
    its('content') { should match %r{/opt/intel/libfabric/[^/\s]+/etc/modulefiles/} }
  end
end

control 'tag:install_tag:config_intel_mpi_installed' do
  title "intel_mpi should be installed with the corresponding environment-modules"

  # Intel MPI is installed on x86 only. Skip compute and login nodes, which mount /opt/intel from the head node
  # (an empty drive in kitchen tests). Do not depend on install-time node['conditions'] or on node_type == 'HeadNode':
  # neither holds both in the build-image test phase and in config kitchen tests, so the control would never run.
  only_if { !os_properties.arm? && !instance.compute_node? && !instance.login_node? }

  # The major_minor_version set by the install recipe is missing from the attributes dumped at config time,
  # so derive it from the dependencies.yaml entry, which is a default attribute in every phase.
  intelmpi_major_minor_version = node['cluster']['intel_mpi']['version'].split('.')[0, 2].join('.')

  describe bash("unset MODULEPATH && source /etc/profile.d/modules.sh && module load intelmpi && mpirun --help") do
    its('exit_status') { should eq(0) }
    its('stdout') { should match(/Version #{intelmpi_major_minor_version}/) }
  end
end
