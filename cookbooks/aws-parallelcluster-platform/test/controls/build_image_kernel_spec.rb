# Copyright:: 2026 Amazon.com, Inc. or its affiliates. All Rights Reserved.
#
# Licensed under the Apache License, Version 2.0 (the "License").
# You may not use this file except in compliance with the License. A copy of the License is located at
#
# http://aws.amazon.com/apache2.0/
#
# or in the "LICENSE.txt" file accompanying this file.
# This file is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, express or implied.
# See the License for the specific language governing permissions and limitations under the License.

# build_image_kernel installs the packages of the running kernel, so these controls run on EC2 only.

control 'tag:pre_install_build_image_kernel_packages_installed' do
  title 'Check the packages matching the running kernel are installed'
  only_if { !os_properties.on_docker? }

  kernel_release = command('uname -r').stdout.strip
  if os_properties.debian_family?
    packages = ["linux-headers-#{kernel_release}"]
  else
    prefix = os_properties.alinux2023? && kernel_release.start_with?('6.12.') ? 'kernel6.12' : 'kernel'
    suffixes = %w(headers devel modules-extra)
    suffixes << 'devel-matched' if os.release.to_i == 9 && !os_properties.alinux?
    packages = suffixes.map { |suffix| "#{prefix}-#{suffix}-#{kernel_release}" }
  end

  packages.each do |package_name|
    describe command(os_properties.debian_family? ? "dpkg -s #{package_name}" : "rpm -q #{package_name}") do
      its('exit_status') { should eq 0 }
    end
  end
end

control 'tag:pre_install_build_image_kernel_packages_locked' do
  title 'Check the kernel packages are locked and the marker for :unpin is written'
  only_if { !os_properties.on_docker? }

  describe file('/opt/parallelcluster/pin_kernel') do
    its('content') { should eq "yes\n" }
  end

  if os_properties.debian_family?
    locked_packages = %w(linux-aws linux-base linux-headers-aws linux-image-aws) + command('apt-cache pkgnames linux-modules-extra-aws').stdout.split
    lock_list = command('apt-mark showhold').stdout
  else
    prefix = os_properties.alinux2023? && command('uname -r').stdout.strip.start_with?('6.12.') ? 'kernel6.12' : 'kernel'
    locked_packages = [prefix] + %w(core modules modules-extra).map { |suffix| "#{prefix}-#{suffix}" }
    locked_packages += %w(rocky-release rocky-repos) if os_properties.rocky?
    locked_packages += %w(redhat-release) if os_properties.redhat?
    lock_list = command('yum versionlock list').stdout
  end

  locked_packages.each do |package_name|
    describe "Lock of #{package_name}" do
      subject { lock_list }
      # apt-mark lists the names; versionlock lists name-epoch:version-release.arch
      it { should match(/^#{Regexp.escape(package_name)}(-\d+:|$)/) }
    end
  end
end

control 'tag:pre_install_build_image_kernel_releasever_pinned' do
  title 'Check the releasever is pinned on RHEL 9 and Rocky 9'
  only_if { !os_properties.on_docker? && (os_properties.redhat9? || (os_properties.rocky? && os.release.to_i == 9)) }

  describe file('/etc/yum/vars/releasever') do
    its('content') { should eq "#{command('. /etc/os-release && echo $VERSION_ID').stdout.strip}\n" }
  end
end
