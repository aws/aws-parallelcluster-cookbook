# frozen_string_literal: true
#
# Copyright:: 2026 Amazon.com, Inc. or its affiliates. All Rights Reserved.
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

# Shared by Amazon Linux 2023, RHEL 8/9 and Rocky 8/9 (platforms 'amazon', 'redhat' and 'rocky')
action_class do
  def pin_kernel
    pin_releasever if pin_releasever?
    kernel_packages.each { |package_name| install_kernel_package(package_name) }
    lock_packages
  end

  def kernel_packages_prefix
    'kernel'
  end

  def kernel_package_suffixes
    %w(headers devel modules-extra)
  end

  def kernel_packages
    kernel_package_suffixes.map { |suffix| "#{kernel_packages_prefix}-#{suffix}-#{new_resource.kernel_release}" }
  end

  def locked_packages
    [kernel_packages_prefix] + %w(core modules modules-extra).map { |suffix| "#{kernel_packages_prefix}-#{suffix}" } + release_packages
  end

  def release_packages
    []
  end

  def pin_releasever?
    false
  end

  def install_kernel_package(package_name)
    package package_name
  end

  # Same value as VERSION_ID in /etc/os-release
  def version_id
    node.dig('os_release', 'version_id') || node['platform_version']
  end

  def package_available?(package_name)
    shell_out('yum', '-q', 'list', package_name).exitstatus.zero?
  end
end
