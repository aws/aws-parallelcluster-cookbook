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

# Rocky 8/9 only (platform 'rocky')
# Rocky moves the packages of the previous minor releases to the vault. As `yum install || vault || rpm`, any failure
# of the first two attempts falls through to the next one; the build fails only if the vault rpm fails too.
action_class do
  def vault_baseurl_pattern
    %r{^#baseurl=(https?)://dl\.rockylinux\.org/\$contentdir}
  end

  def release_packages
    %w(rocky-release rocky-repos)
  end

  def vault_repository
    'BaseOS'
  end

  def vault_rpm_url(kernel_package)
    "https://dl.rockylinux.org/vault/rocky/#{version_id}/#{vault_repository}/#{node['kernel']['machine']}/os/Packages/k/#{kernel_package}.rpm"
  end

  def install_kernel_package(kernel_package)
    package "#{kernel_package} from the enabled repositories" do
      package_name kernel_package
      ignore_failure true
    end

    # The vault baseurls stay enabled after the build
    ::Dir.glob('/etc/yum.repos.d/*.repo').each do |repo_file|
      filter_lines "Enable the Rocky vault baseurl in #{repo_file} for #{kernel_package}" do
        path repo_file
        filters(substitute: [vault_baseurl_pattern, vault_baseurl_pattern, 'baseurl=\1://dl.rockylinux.org/vault/rocky'])
        not_if { package_installed?(kernel_package) }
      end
    end

    package "#{kernel_package} from the vault repositories" do
      package_name kernel_package
      flush_cache({ before: true })
      ignore_failure true
      not_if { package_installed?(kernel_package) }
    end

    # Download into exec_tmp_dir, which ami_cleanup.sh empties, so the rpm is not left in the AMI
    rpm_path = "#{node['cluster']['exec_tmp_dir']}/#{kernel_package}.rpm"
    # base_dir is created by :pin
    directory node['cluster']['exec_tmp_dir'] do
      not_if { package_installed?(kernel_package) }
    end

    remote_file rpm_path do
      source vault_rpm_url(kernel_package)
      not_if { package_installed?(kernel_package) }
    end

    package "#{kernel_package} from the vault rpm" do
      package_name kernel_package
      source rpm_path
      not_if { package_installed?(kernel_package) }
    end
  end
end
