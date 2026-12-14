# frozen_string_literal: true

#
# Copyright:: 2023 Amazon.com, Inc. or its affiliates. All Rights Reserved.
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

action :setup do
  # Add MySQL source file
  action_create_source_link

  # Download the MySQL community client RPMs listed in dependencies.yaml for this OS and arch,
  # then install them in a single yum transaction so interdependencies resolve.
  rpm_files = dependency_files('mysql').map do |record|
    rpm = "/tmp/#{ParallelClusterDependencies.file_name(record)}"
    dependency_download "mysql #{::File.basename(rpm)}" do
      dependency 'mysql'
      file_record record
      destination rpm
    end
    rpm
  end

  bash 'Install MySQL packages' do
    user 'root'
    group 'root'
    cwd '/tmp'
    code <<-MYSQL
        set -e
        yum install -y #{rpm_files.join(' ')}
    MYSQL
  end
end
