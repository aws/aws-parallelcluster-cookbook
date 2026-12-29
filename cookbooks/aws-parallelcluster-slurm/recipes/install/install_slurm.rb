# frozen_string_literal: true

#
# Cookbook:: aws-parallelcluster-slurm
# Recipe:: install_slurm
#
# Copyright:: 2013-2021 Amazon.com, Inc. or its affiliates. All Rights Reserved.
#
# Licensed under the Apache License, Version 2.0 (the "License"). You may not use this file except in compliance with the
# License. A copy of the License is located at
#
# http://aws.amazon.com/apache2.0/
#
# or in the "LICENSE.txt" file accompanying this file. This file is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES
# OR CONDITIONS OF ANY KIND, express or implied. See the License for the specific language governing permissions and
# limitations under the License.

slurm_dependencies 'Install slurm dependencies'

slurm_install_dir = node['cluster']['slurm']['install_dir']

slurm_version = node['cluster']['slurm']['version']
slurm_commit = node['cluster']['slurm']['commit']
slurm_branch = node['cluster']['slurm']['branch']
slurm_dev_ref = slurm_commit.empty? ? slurm_branch : slurm_commit
if slurm_dev_ref.empty?
  # The SchedMD release tarball of the version, e.g. slurm-25.11.10.tar.bz2 for 25-11-10-1. Its sources go to the
  # directory the GitHub tag archive used (slurm-slurm-25-11-10-1), where tools such as the in-place Slurm upgrade
  # script look for them.
  slurm_tar_name = "slurm-#{slurm_version.split('-').first(3).join('.')}.tar.bz2"
  slurm_source_dir = "slurm-slurm-#{slurm_version}"
else
  # Development builds of a Slurm commit or branch: the GitHub archive (or a copy under base_url).
  slurm_tar_name = "#{slurm_dev_ref}.tar.gz"
  slurm_source_dir = "slurm-#{slurm_dev_ref}"
end
slurm_tarball = "#{node['cluster']['sources_dir']}/#{slurm_tar_name}"
slurm_url = "#{node['cluster']['slurm']['base_url']}/#{slurm_tar_name}"
slurm_sha256 = if slurm_branch.empty?
                 node['cluster']['slurm']['sha256']
               end

include_recipe 'aws-parallelcluster-slurm::slurm_users'

# Get slurm tarball.
# When base_url points to an s3:// location (e.g. a private bucket), use remote_object,
# which performs an authenticated download via `aws s3 cp`.
if slurm_url.start_with?('s3://')
  remote_object slurm_tarball do
    url slurm_url
    destination slurm_tarball
  end
else
  remote_file slurm_tarball do
    source slurm_url
    mode '0644'
    retries 3
    retry_delay 5
    checksum slurm_sha256
    action :create_if_missing
  end
end

# Copy Slurm patches
remote_directory "#{node['cluster']['sources_dir']}/slurm_patches" do
  source 'install_slurm/slurm_patches'
  mode '0755'
  action :create
  recursive true
end

# Copy Slurm patches from S3 if passed via dna.json
if !node['cluster']['slurm_patches_s3_archive'].nil? && !node['cluster']['slurm_patches_s3_archive'].empty?
  remote_object 'Retrieve Custom Slurm Settings' do
    url node['cluster']['slurm_patches_s3_archive']
    destination "#{node['cluster']['sources_dir']}/slurm_patches_from_s3.tar.gz"
    sensitive true
  end

  bash 'extract Slurm patches from archive' do
    user 'root'
    group 'root'
    cwd "#{node['cluster']['sources_dir']}/slurm_patches"
    code <<-UNTAR
    set -e
    tar xf #{node['cluster']['sources_dir']}/slurm_patches_from_s3.tar.gz
    UNTAR
  end
end

# Install Slurm
bash 'make install' do
  not_if { redhat_on_docker? }
  user 'root'
  group 'root'
  cwd Chef::Config[:file_cache_path]
  code <<-SLURM
    set -e

    # python3 is required to build slurm >= 20.02
    source #{cookbook_virtualenv_path}/bin/activate

    mkdir -p #{slurm_source_dir}
    tar xf #{slurm_tarball} -C #{slurm_source_dir} --strip-components 1
    cd #{slurm_source_dir}

    # Apply possible Slurm patches
    shopt -s nullglob  # with this an empty slurm_patches directory does not trigger the loop
    for patch in #{node['cluster']['sources_dir']}/slurm_patches/*.diff; do
      echo "Applying patch ${patch}..."
      patch --ignore-whitespace -p1 < ${patch}
      echo "...DONE."
    done
    shopt -u nullglob

    # Configure Slurm
    ./configure --prefix=#{slurm_install_dir} --with-pmix=/opt/pmix --with-jwt=/opt/libjwt --enable-slurmrestd

    # Build Slurm
    CORES=$(grep processor /proc/cpuinfo | wc -l)
    make -j $CORES
    make install
    make install-contrib

    deactivate
  SLURM
  # TODO: Fix, so it works for upgrade
  creates "#{slurm_install_dir}/bin/srun"
end

# Copy required licensing files
directory "#{node['cluster']['license_dir']}/slurm"

bash 'copy license stuff' do
  not_if { redhat_on_docker? }
  user 'root'
  group 'root'
  cwd Chef::Config[:file_cache_path]
  code <<-SLURMLICENSE
    set -e
    cd #{slurm_source_dir}
    cp -v COPYING #{node['cluster']['license_dir']}/slurm/COPYING
    cp -v DISCLAIMER #{node['cluster']['license_dir']}/slurm/DISCLAIMER
    cp -v LICENSE.OpenSSL #{node['cluster']['license_dir']}/slurm/LICENSE.OpenSSL
    cp -v README.md #{node['cluster']['license_dir']}/slurm/README.md
  SLURMLICENSE
  # TODO: Fix, so it works for upgrade
  creates "#{node['cluster']['license_dir']}/slurm/README.md"
end

file '/etc/ld.so.conf.d/slurm.conf' do
  not_if { redhat_on_docker? }
  content "#{slurm_install_dir}/lib/"
  mode '0744'
end
