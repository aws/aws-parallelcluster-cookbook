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
  grub_file = '/etc/default/grub'

  # add_to_list edits an existing line only; a missing file still fails below
  append_if_no_line "Add #{new_resource.grub_variable}" do
    path grub_file
    line "#{new_resource.grub_variable}=\"\""
    only_if { ::File.exist?(grub_file) && !grub_variable_set?(grub_file, new_resource.grub_variable) }
  end

  new_resource.arguments.each do |argument|
    add_to_list "Add #{argument} to #{new_resource.grub_variable}" do
      path grub_file
      # Anchored, to skip commented lines
      pattern "^#{new_resource.grub_variable}=\""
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

  update_boot_entries
end

action_class do
  # Overridden where the regenerated configuration does not reach the boot entries
  def update_boot_entries; end

  def grub_variable_set?(grub_file, grub_variable)
    ::File.foreach(grub_file).any? { |line| line.start_with?("#{grub_variable}=") }
  end
end
