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

unified_mode true
default_action :setup

property :sources_dir, String
property :region, String
property :aws_domain, String

# ArmPL and the GCC it is built with come from dependencies.yaml (armpl, gcc9, gcc11).

action :setup do
  return unless node['conditions']['arm_pl_supported']

  new_resource.sources_dir = new_resource.sources_dir || node['cluster']['sources_dir']
  new_resource.region = new_resource.region || node['cluster']['region']
  new_resource.aws_domain = new_resource.aws_domain || aws_domain

  directory new_resource.sources_dir do
    recursive true
  end

  modules 'Prerequisite: Environment modules'
  build_tools 'Prerequisite: build tools'
  package %w(wget bzip2)

  armpl_version = dependency_version('armpl')
  armpl_tarball_name = dependency_file_name('armpl')

  armpl_installer = "#{new_resource.sources_dir}/#{armpl_tarball_name}"

  armpl_name = "arm-performance-libraries_#{armpl_version}_#{package_manager}"

  # download ArmPL tarball
  dependency_download 'armpl' do
    destination armpl_installer
    not_if { ::File.exist?("/opt/arm/armpl/#{armpl_version}") }
  end

  bash "install arm performance library" do
    cwd new_resource.sources_dir
    code <<-ARMPL
      set -e
      tar -xf #{armpl_tarball_name}
      cd #{armpl_name}/
      ./#{armpl_name}.sh --accept --install-to /opt/arm/armpl/#{armpl_version}
      cd ..
      rm -rf #{armpl_name}*
    ARMPL
    creates "/opt/arm/armpl/#{armpl_version}"
  end

  # create armpl module directory
  directory "#{modulefile_dir}/armpl"

  armpl_license_dir = "/opt/arm/armpl/#{armpl_version}/arm-performance-libraries_#{armpl_version}_gcc/license_terms"

  # arm performance library modulefile configuration
  template "#{modulefile_dir}/armpl/#{armpl_version}" do
    source 'arm_pl/armpl_modulefile.erb'
    cookbook 'aws-parallelcluster-platform'
    user 'root'
    group 'root'
    mode '0755'
    variables(
      armpl_version: armpl_version,
      armpl_license_dir: armpl_license_dir,
      gcc_major_minor_version: gcc_major_minor_version
    )
  end

  gcc_version = dependency_version(gcc_dependency)
  gcc_tarball = "#{new_resource.sources_dir}/#{dependency_file_name(gcc_dependency)}"
  gcc_prerequisites_dir = "#{new_resource.sources_dir}/gcc-#{gcc_version}-prerequisites"

  # Get gcc tarball
  dependency_download gcc_dependency do
    destination gcc_tarball
  end

  # Get the gcc prerequisites (gmp, mpfr, mpc, isl), so download_prerequisites only checks and unpacks them.
  # This supports build image in isolated environments.
  directory gcc_prerequisites_dir
  dependency_files("#{gcc_dependency}_prerequisites").each do |record|
    prerequisite_path = "#{gcc_prerequisites_dir}/#{ParallelClusterDependencies.file_name(record)}"
    dependency_download "#{gcc_dependency}_prerequisites #{::File.basename(prerequisite_path)}" do
      dependency "#{gcc_dependency}_prerequisites"
      file_record record
      destination prerequisite_path
    end
  end

  # Install gcc
  bash 'make install' do
    user 'root'
    group 'root'
    cwd new_resource.sources_dir
    code <<-GCC
        set -e

        # Remove dir if it exists. This happens in case of retries.
        rm -rf gcc-#{gcc_version}
        tar -xf #{gcc_tarball}
        cd gcc-#{gcc_version}
        # download_prerequisites skips archives that are already there (--no-force is the default),
        # then checks their sha512 and unpacks them.
        cp #{gcc_prerequisites_dir}/* .
        ./contrib/download_prerequisites
        mkdir build && cd build
        ../configure --prefix=/opt/arm/armpl/gcc/#{gcc_version} --disable-bootstrap --enable-checking=release --enable-languages=c,c++,fortran --disable-multilib
        CORES=$(grep processor /proc/cpuinfo | wc -l)
        make -j $CORES
        make install
    GCC
    retries 5
    retry_delay 10
    creates '/opt/arm/armpl/gcc'
  end

  gcc_modulefile = "/opt/arm/armpl/#{armpl_version}/modulefiles/armpl/gcc-#{gcc_major_minor_version}"

  # gcc modulefile configuration
  template gcc_modulefile do
    source 'arm_pl/gcc_modulefile.erb'
    cookbook 'aws-parallelcluster-platform'
    user 'root'
    group 'root'
    mode '0755'
    variables(
      gcc_version: gcc_version
    )
  end

  # save ArmPL and gcc versions on the node environment so that they will be available
  # to dependencies (for instance, test code)
  # Complete versions are intentionally redundant.
  node.default['cluster']['armpl']['version'] = armpl_version
  node.default['cluster']['armpl']['gcc']['major_minor_version'] = gcc_major_minor_version
  node.default['cluster']['armpl']['gcc']['patch_version'] = gcc_version.split('.')[2]
  node.default['cluster']['armpl']['gcc']['version'] = gcc_version

  node_attributes "dump node attributes"
end

action_class do
  def modulefile_dir
    '/usr/share/Modules/modulefiles'
  end

  def package_manager
    if platform_family?('debian')
      'deb'
    else
      'rpm'
    end
  end

  # GCC major.minor ArmPL is built with on this OS, e.g. '11.3', for the module file.
  def gcc_major_minor_version
    dependency_version(gcc_dependency).split('.')[0, 2].join('.')
  end
end
