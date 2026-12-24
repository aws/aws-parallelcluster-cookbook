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

control 'tag:init_nfs_client_firewall_configured' do
  only_if { !os_properties.on_docker? }

  describe service('parallelcluster-nfs-client-firewall') do
    it { should be_installed }
    it { should be_enabled }
  end

  %w(iptables ip6tables).each do |cmd|
    describe bash("#{cmd} -C OUTPUT -j PARALLELCLUSTER_NFS_CLIENT") do
      its('exit_status') { should eq 0 }
    end

    describe bash("#{cmd} -S PARALLELCLUSTER_NFS_CLIENT") do
      its('stdout') { should match /-p tcp .*--dport 2049 .*--uid-owner 1-4294967294 .*REJECT/ }
      its('stdout') { should match /-p udp .*--dport 2049 .*--uid-owner 1-4294967294 .*REJECT/ }
    end
  end

  # Running the script again leaves the same rules
  describe bash("#{node['cluster']['scripts_dir']}/nfs-client-firewall.sh > /dev/null && iptables -S OUTPUT | grep -c PARALLELCLUSTER_NFS_CLIENT") do
    its('stdout') { should eq "1\n" }
  end

  # Listen on the NFS port locally: root can connect, other users cannot
  describe bash(<<~SCRIPT) do
    python3 -c 'import socket, time; s = socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1); s.bind(("127.0.0.1", 2049)); s.listen(); time.sleep(15)' &
    sleep 2
    timeout 5 bash -c 'exec 3<>/dev/tcp/127.0.0.1/2049' && echo ROOT_CONNECTED
    sudo -u nobody timeout 5 bash -c 'exec 3<>/dev/tcp/127.0.0.1/2049' && echo NOBODY_CONNECTED
    kill %1
  SCRIPT
    its('stdout') { should match /ROOT_CONNECTED/ }
    its('stdout') { should_not match /NOBODY_CONNECTED/ }
  end
end
