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

unified_mode true
default_action :pin

# Same value as `uname -r`
property :kernel_release, String, default: lazy { node['kernel']['release'] }

action :pin do
  directory node['cluster']['base_dir']

  pin_kernel
end

# Run at the end of aws-parallelcluster-entrypoints::install: removes only the locks and the releasever set by :pin.
# The markers skip what :pin did not do, e.g. when install runs without pre_install in the kitchen tests.
action :unpin do
  if ::File.exist?(kernel_marker)
    locked_packages.each do |package_name|
      package_lock package_name do
        action :unlock
      end
    end

    file kernel_marker do
      action :delete
    end
  end

  # The marker exists only on RHEL 9 and Rocky 9. The releasever goes first: a failed run keeps the marker for the retry.
  if ::File.exist?(releasever_marker)
    file releasever_file do
      action :delete
    end

    file releasever_marker do
      action :delete
    end
  end
end

action_class do
  # Written by :pin when it locks the kernel packages; :unpin removes the locks when this marker exists
  def kernel_marker
    "#{node['cluster']['base_dir']}/pin_kernel"
  end

  def releasever_file
    '/etc/yum/vars/releasever'
  end

  # Written by :pin when it pins the releasever; :unpin removes the releasever when this marker exists
  def releasever_marker
    "#{node['cluster']['base_dir']}/pin_releasever"
  end

  # Same list for :pin and :unpin, as the kernel does not change in between
  def lock_packages
    # Written before the locks, so that a failed run never leaves a lock without the marker
    file kernel_marker do
      content "yes\n"
      owner 'root'
      group 'root'
      mode '0644'
    end

    locked_packages.each { |package_name| package_lock package_name }
  end
end
