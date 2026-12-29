# frozen_string_literal: true

#
# Copyright:: 2026 Amazon.com, Inc. or its affiliates. All Rights Reserved.
#
# Licensed under the Apache License, Version 2.0 (the "License"). You may not use this file except in compliance with the
# License. A copy of the License is located at
#
# http://aws.amazon.com/apache2.0/
#
# or in the "LICENSE.txt" file accompanying this file. This file is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES
# OR CONDITIONS OF ANY KIND, express or implied. See the License for the specific language governing permissions and
# limitations under the License.

# Run only by build-image, before the reboot that precedes aws-parallelcluster-entrypoints::install; never by the
# cluster bootstrap. setup_proxy goes first, so that the proxy applies to every yum/apt call and download that follows,
# and to the component's shell steps that source the proxy env file.

os_type 'Validate OS type specified by the user is the same as the OS identified by Ohai'

include_recipe "aws-parallelcluster-shared::setup_proxy" if node['cluster']['install_http_proxy_address']

log 'kernel version' do
  message "Kernel version is #{node['kernel']['release']}"
end

# Install the packages matching the running kernel and lock the kernel, so that the reboot does not change it.
# aws-parallelcluster-entrypoints::install removes the locks at its end.
build_image_kernel 'pin'

# After the pin, so that on rhel9/rocky9 it resolves against the pinned releasever
install_packages 'upgrade ca-certificates' do
  action :upgrade_ca_certificates
end

grub_cmdline 'disable nouveau' do
  arguments %w(rd.driver.blacklist=nouveau nouveau.modeset=0)
end

install_packages 'build image prerequisites' do
  action :install_build_image_prerequisites
end
