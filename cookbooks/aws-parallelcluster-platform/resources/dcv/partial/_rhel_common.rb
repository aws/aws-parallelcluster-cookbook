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

def dcv_sha256sum
  if arm_instance?
    case el_string
    when "amzn2023"
      # ALINUX2023
      "b132979e66e2c74378e72d05cd5d03b8f579be03efc609302cd97ce7c2dec43f"
    when "el8"
      # RHEL and Rocky8
      'f413d5467a205866151cc36a96a6c501f2572bfdfc2dd5d569a2e9659341affd'
    when "el9"
      # RHEL and Rocky9
      'a00ffed838e8a455d6e7e8302aacec02325b96d9e8f14d8c6d581b22ccaa7c4d'
    else
      ''
    end
  else
    case el_string
    when "amzn2023"
      # ALINUX2023
      "5e4c2a057371f2ad450f3790a778a3117bc419f4c06b65223a5790e74bc56c7c"
    when "el8"
      # RHEL and Rocky8
      'a09dc9de0e6417a447f973e377c83f4a68b43710cbcaaa8ff1170ad462266ac7'
    when "el9"
      # RHEL and Rocky9
      '5e209ffa1c913d47325a534a86f5cbed905d0e639def6cf3ec83a164fb892f26'
    else
      ''
    end
  end
end

def el_string
  if platform?('amazon')
    "amzn#{node['platform_version'].to_i}"
  else
    "el#{node['platform_version'].to_i}"
  end
end

def dcv_package
  "nice-dcv-#{node['cluster']['dcv']['version']}-#{el_string}-#{dcv_url_arch}"
end

def dcv_server
  "nice-dcv-server-#{node['cluster']['dcv']['server']['version']}.#{el_string}.#{dcv_url_arch}.rpm"
end

def xdcv
  "nice-xdcv-#{node['cluster']['dcv']['xdcv']['version']}.#{el_string}.#{dcv_url_arch}.rpm"
end

def dcv_web_viewer
  "nice-dcv-web-viewer-#{node['cluster']['dcv']['web_viewer']['version']}.#{el_string}.#{dcv_url_arch}.rpm"
end

def dcv_gl
  "nice-dcv-gl-#{node['cluster']['dcv']['gl']['version']}.#{el_string}.#{dcv_url_arch}.rpm"
end

action_class do
  def pre_install
    # Install the desktop environment and the desktop manager packages
    execute 'Install gnome desktop' do
      command 'yum -y install @gnome'
      retries 3
      retry_delay 5
    end
    # Install X Window System (required when using GPU acceleration)
    package "xorg-x11-server-Xorg" do
      retries 3
      retry_delay 5
    end

    # libvirtd service creates virtual bridge interfaces.
    # It's provided by libvirt-daemon, installed as requirement for gnome-boxes, included in @gnome.
    # Open MPI does not ignore other local-only devices other than loopback:
    # if virtual bridge interface is up, Open MPI assumes that that network is usable for MPI communications.
    # This is incorrect and it led to MPI applications hanging when they tried to send or receive MPI messages
    # see https://www.open-mpi.org/faq/?category=tcp#tcp-selection for details
    service 'libvirtd' do
      action %i(disable stop)
    end
  end

  def post_install
    if x86_instance?
      # Download dependencies for nice-dcv-gl (for offline installation during cluster creation)
      dcv_gl_deps_dir = "#{node['cluster']['sources_dir']}/dcv-gl-deps"
      dcv_gl_package = "#{node['cluster']['sources_dir']}/#{dcv_package}/#{dcv_gl}"
      directory dcv_gl_deps_dir

      # Use --resolve to download all transitive dependencies
      download_cmd = "dnf download --destdir=#{dcv_gl_deps_dir} --resolve #{dcv_gl_package}"
      execute 'download dcv-gl dependencies' do
        command download_cmd
        retries 3
        retry_delay 5
      end

      # Remove dcv-gl package itself (we only want dependencies in dcv_gl_deps_dir)
      execute 'remove dcv-gl from deps dir' do
        command "rm -f #{dcv_gl_deps_dir}/nice-dcv-gl-*.rpm"
        only_if { ::Dir.exist?(dcv_gl_deps_dir) }
      end
    end

    # stop firewall
    service "firewalld" do
      action %i(disable stop)
    end

    include_recipe 'aws-parallelcluster-platform::disable_selinux'
  end

  def install_dcv_gl
    # The following installation happens during cluster creation time.
    # So `rpm` installation is needed to remove requirement of Internet access.
    # Install dependencies from downloaded RPMs (offline)
    dcv_gl_deps_dir = "#{node['cluster']['sources_dir']}/dcv-gl-deps"
    execute 'install dcv-gl dependencies offline' do
      command "rpm -ivh #{dcv_gl_deps_dir}/*.rpm"
      only_if { ::Dir.exist?(dcv_gl_deps_dir) && !::Dir.empty?(dcv_gl_deps_dir) }
      retries 3
      retry_delay 5
    end

    package = "#{node['cluster']['sources_dir']}/#{dcv_package}/#{dcv_gl}"
    # Install dcv-gl without repo access
    execute 'install dcv-gl offline' do
      command "rpm -ivh #{package}"
      retries 3
      retry_delay 5
    end
  end
end
