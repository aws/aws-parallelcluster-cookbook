# Copyright:: 2023 Amazon.com, Inc. or its affiliates. All Rights Reserved.
#
# Licensed under the Apache License, Version 2.0 (the "License").
# You may not use this file except in compliance with the License. A copy of the License is located at
#
# http://aws.amazon.com/apache2.0/
#
# or in the "LICENSE.txt" file accompanying this file.
# This file is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, express or implied.
# See the License for the specific language governing permissions and limitations under the License.

control 'tag:install_ami_cleanup_file_created' do
  title 'Check that ami_cleanup.sh file exists'

  describe file("/usr/local/sbin/ami_cleanup.sh") do
    it { should exist }
    its('mode') { should cmp '0755' }
    its('owner') { should eq 'root' }
    its('group') { should eq 'root' }
    its('content') { should_not be_empty }
  end
end

control 'tag:install_ami_cleanup_removes_hostname' do
  title 'Check that ami_cleanup.sh removes /etc/hostname, so that new instances do not boot with the build instance hostname'

  describe file("/usr/local/sbin/ami_cleanup.sh") do
    its('content') { should match %r{^rm -f /etc/hostname$} }
  end
end
