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
default_action :add_driver_repo

# The CUDA repo bundles its own driver stack, so the two local repos must never be registered at the same time (see nvidia_install recipe).

# run_state keys tracking the repos this run added, so :remove_* only cleans up what :add_* installed.
DRIVER_REPO_ADDED = 'nvidia_driver_repo_added'
CUDA_REPO_ADDED = 'nvidia_cuda_repo_added'

# The local-repo packages come from dependencies.yaml (nvidia_driver and cuda). Their installed package
# names are read from the downloaded files, so the cookbook needs no knowledge of NVIDIA's file names.
DRIVER_REPO_NAME = 'nvidia_driver_repo_package'
CUDA_REPO_NAME = 'nvidia_cuda_repo_package'

# Register the driver local repo unless the driver is already installed (e.g. pre-baked AMI).
action :add_driver_repo do
  return unless nvidia_enabled?
  return if on_docker?
  return if ::File.exist?('/usr/bin/nvidia-smi')

  path = local_repo_path('nvidia_driver')
  dependency_download 'nvidia_driver' do
    destination path
  end

  action_install_local_repo(path, DRIVER_REPO_NAME)
  node.run_state[DRIVER_REPO_ADDED] = true

  # Make the repo packages visible to the driver-stack installs.
  action_refresh_repo_cache
end

# Register the CUDA local repo unless CUDA is already installed.
action :add_cuda_repo do
  return unless nvidia_enabled?
  return if on_docker?
  return if ::File.exist?('/usr/local/cuda')

  path = local_repo_path('cuda')
  dependency_download 'cuda' do
    destination path
  end

  action_install_local_repo(path, CUDA_REPO_NAME)
  node.run_state[CUDA_REPO_ADDED] = true

  action_refresh_repo_cache
end

# Remove the driver local repo and its installer if this run added them.
action :remove_driver_repo do
  return unless node.run_state[DRIVER_REPO_ADDED]

  action_remove_local_repo(local_repo_path('nvidia_driver'), DRIVER_REPO_NAME)
end

# Remove the CUDA local repo and its installer if this run added them.
action :remove_cuda_repo do
  return unless node.run_state[CUDA_REPO_ADDED]

  action_remove_local_repo(local_repo_path('cuda'), CUDA_REPO_NAME)
end

action_class do
  # Local path of a downloaded local-repo package.
  def local_repo_path(dependency_name)
    "#{node['cluster']['sources_dir']}/#{dependency_file_name(dependency_name)}"
  end

  def action_install_local_repo(path, run_state_key)
    ruby_block "Read the package name of #{::File.basename(path)}" do
      block { node.run_state[run_state_key] = local_repo_package_name(path) }
    end
    install_local_repo(path, run_state_key)
  end

  def action_remove_local_repo(path, run_state_key)
    package "Remove #{::File.basename(path)}" do
      package_name lazy { node.run_state[run_state_key] }
      action local_repo_remove_action
    end

    file path do
      action :delete
    end

    action_refresh_metadata
  end
end
