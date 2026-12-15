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

unified_mode true
default_action :append

property :arguments, Array, required: true
property :grub_variable, String, default: 'GRUB_CMDLINE_LINUX'

action :append do
  new_resource.arguments.each do |argument|
    add_to_list "Add #{argument} to #{new_resource.grub_variable}" do
      path '/etc/default/grub'
      pattern "#{new_resource.grub_variable}=\""
      delim [' ']
      ends_with '"'
      entry argument
      ignore_missing false
    end
  end

  # Regenerate even when the arguments were already there, as the former build-image step did
  execute "Regenerate grub configuration for #{new_resource.name}" do
    command grub_regenerate_command
  end
end
