# frozen_string_literal: true
#
# Copyright:: 2013-2023 Amazon.com, Inc. or its affiliates. All Rights Reserved.
#
# Licensed under the Apache License, Version 2.0 (the "License").
# You may not use this file except in compliance with the License.
# A copy of the License is located at
#
# http://aws.amazon.com/apache2.0/
#
# or in the "LICENSE.txt" file accompanying this file.
# This file is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, express or implied.
# See the License for the specific language governing permissions and limitations under the License.

action :install_package do
  # The DCGM packages of this node: core, the build for the CUDA major the AMI ships, and the packages they require.
  package_files = dependency_files('dcgm').map do |record|
    package_file = "#{node['cluster']['sources_dir']}/#{ParallelClusterDependencies.file_name(record)}"
    dependency_download "dcgm #{::File.basename(package_file)}" do
      dependency 'dcgm'
      file_record record
      destination package_file
    end
    package_file
  end

  bash "Install DCGM" do
    user 'root'
    cwd node['cluster']['sources_dir']
    code <<-DCGM_INSTALL
    set -e
    yum install -y #{package_files.join(' ')}
    DCGM_INSTALL
    retries 3
    retry_delay 5
  end
end
