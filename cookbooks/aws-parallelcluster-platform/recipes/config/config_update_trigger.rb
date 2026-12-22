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

# The head node is the only writer of the update trigger file: it creates it empty before any compute or login node
# starts, and writes the cluster config version into it on every cluster update.
# Compute and login nodes only read it, see config_check_update_systemd_service.
return unless node['cluster']['node_type'] == 'HeadNode'

file node['cluster']['update']['trigger_file'] do
  content ''
  owner 'root'
  group 'root'
  mode '0644'
  action :create_if_missing
end
