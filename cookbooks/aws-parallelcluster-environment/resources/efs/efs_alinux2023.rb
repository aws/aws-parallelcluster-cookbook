# frozen_string_literal: true

# Copyright:: 2024 Amazon.com, Inc. or its affiliates. All Rights Reserved.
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

provides :efs, platform: 'amazon' do |node|
  node['platform_version'].to_i == 2023
end

use 'partial/_common'
use 'partial/_mount_umount'

action :install_utils do
  return if _skip_efs_utils_install?

  return if already_installed?

  # ADC (us-iso*) can't reach the EFS repo, so there we use the OS repo.
  if aws_region.start_with?("us-iso")
    action_install_efs_utils_within_major
  else
    action_install_efs_utils_from_efs_repo
  end
  action_increase_poll_interval
end

# The OS repo doesn't have all the releases of a major (e.g. it has no 3.4.0), so install from the EFS repo.
# The repo is used only by this command and is not left on the node. It needs a higher priority than the OS repo,
# otherwise dnf ignores its package.
action :install_efs_utils_from_efs_repo do
  dnf_options = [
    "--repofrompath=efs-utils,#{efs_domain}/repo/rpm/amazon/2023",
    "--setopt=efs-utils.priority=1",
    "--setopt=efs-utils.gpgcheck=1",
    "--setopt=efs-utils.repo_gpgcheck=1",
    "--setopt=efs-utils.gpgkey=#{efs_domain}/efs-utils-armored.gpg",
  ].join(' ')

  execute "install amazon-efs-utils" do
    command "dnf install -y #{dnf_options} 'amazon-efs-utils < #{_efs_utils_major + 1}'"
    retries 3
    retry_delay 5
  end
end
