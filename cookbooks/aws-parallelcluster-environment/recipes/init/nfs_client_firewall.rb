# frozen_string_literal: true

#
# Copyright:: 2026 Amazon.com, Inc. or its affiliates. All Rights Reserved.
#
# Licensed under the Apache License, Version 2.0 (the "License"). You may not use this file except in compliance with the
# License. A copy of the License is located at
#
# http://aws.amazon.com/apache2.0/
#
# or in the "LICENSE.txt" file accompanying this file. This file is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES
# OR CONDITIONS OF ANY KIND, express or implied. See the License for the specific language governing permissions and
# limitations under the License.

return if on_docker?
return unless node['cluster']['nfs_client_firewall']['enabled'] == 'true'

# The rules must be in place before the shared storage is mounted. The service configures them again at every boot
nfs_client_firewall_script = "#{node['cluster']['scripts_dir']}/nfs-client-firewall.sh"

template nfs_client_firewall_script do
  source 'nfs_client_firewall/nfs-client-firewall.sh.erb'
  cookbook 'aws-parallelcluster-environment'
  owner 'root'
  group 'root'
  mode '0744'
end

template '/etc/systemd/system/parallelcluster-nfs-client-firewall.service' do
  source 'nfs_client_firewall/parallelcluster-nfs-client-firewall.service.erb'
  cookbook 'aws-parallelcluster-environment'
  owner 'root'
  group 'root'
  mode '0644'
  variables(script: nfs_client_firewall_script)
end

service 'parallelcluster-nfs-client-firewall' do
  action %i(enable start)
end
