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
  # Name of the package in a local-repo deb, e.g. cuda-repo-ubuntu2204-13-2-local
  def local_repo_package_name(path)
    shell_out!('dpkg-deb', '--field', path, 'Package').stdout.strip
  end

  # Install a local-repo deb (downloaded earlier) and enroll the signing key it ships under /var/<package>/.
  # Its package name is in run_state[run_state_key].
  def install_local_repo(path, run_state_key)
    dpkg_package "Install #{::File.basename(path)}" do
      package_name lazy { node.run_state[run_state_key] }
      source path
      retries 3
      retry_delay 5
    end

    execute "Install keyring of #{::File.basename(path)}" do
      command lazy { "cp /var/#{node.run_state[run_state_key]}/*-keyring.gpg /usr/share/keyrings/" }
    end
  end
end

action :refresh_repo_cache do
  apt_update 'Update apt cache for NVIDIA local repos' do
    action :update
  end
end

# Refresh apt's metadata, e.g. after removing the local repos, so their package
# lists are no longer offered to apt.
action :refresh_metadata do
  apt_update 'Refresh apt metadata after removing NVIDIA local repos' do
    action :update
  end
end

# Purge (not just remove) the local-repo package so its apt source list
# (/etc/apt/sources.list.d/*.list, shipped as a conffile) is deleted too.
# A plain remove keeps that conffile pointing at the now-deleted /var/<repo>
# directory, which makes the subsequent `apt-get update` fail.
def local_repo_remove_action
  :purge
end
