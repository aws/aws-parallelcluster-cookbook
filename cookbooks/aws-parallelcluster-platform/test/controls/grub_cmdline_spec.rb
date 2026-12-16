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

control 'tag:pre_install_grub_cmdline_nouveau_disabled' do
  title 'Check the kernel command line disables nouveau'
  only_if { !os_properties.on_docker? }

  # RHEL/Rocky 9 read the kernel command line from the BLS entries, set with grubby
  el9 = (os_properties.redhat? || os_properties.rocky?) && os.release.to_i == 9

  %w(rd.driver.blacklist=nouveau nouveau.modeset=0).each do |argument|
    describe file('/etc/default/grub') do
      its('content') { should match(/^GRUB_CMDLINE_LINUX=".*\b#{Regexp.escape(argument)}\b.*"$/) }
    end

    describe command('grubby --info=ALL') do
      its('stdout') { should match(/^args=".*\b#{Regexp.escape(argument)}\b.*"$/) }
    end if el9
  end
end
