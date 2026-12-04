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

action_class do
  # Name of the package in a local-repo rpm, e.g. nvidia-driver-local-repo-amzn2023-595.112.07
  def local_repo_package_name(path)
    shell_out!('rpm', '-qp', '--queryformat', '%{NAME}', path).stdout.strip
  end

  # Install a local-repo rpm (downloaded earlier); its package name is in run_state[run_state_key].
  def install_local_repo(path, run_state_key)
    rpm_package "Install #{::File.basename(path)}" do
      package_name lazy { node.run_state[run_state_key] }
      source path
      retries 3
      retry_delay 5
    end
  end
end

action :refresh_repo_cache do
  execute 'Refresh dnf metadata for NVIDIA local repos' do
    command 'dnf clean all'
  end

  dnf_package 'Update dnf cache for NVIDIA local repos' do
    action :flush_cache
  end
end

# Refresh dnf's on-disk metadata, e.g. after removing the local repos, so their
# package lists are no longer offered to dnf.
action :refresh_metadata do
  execute 'Refresh dnf metadata after removing NVIDIA local repos' do
    command 'dnf clean all'
  end
end

# rpm has no purge semantics; a plain remove already deletes the repo's
# .repo file, so removing the local-repo package is sufficient.
def local_repo_remove_action
  :remove
end
