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

# Shared by RHEL 9 and Rocky 9
action_class do
  # From EL 9.3 grub2-mkconfig no longer updates the kernel command line of the BLS entries
  # (/boot/loader/entries), so /etc/default/grub alone does not take effect. Same as c_states.
  def update_boot_entries
    execute "Add the arguments to the boot entries for #{new_resource.name}" do
      command "grubby --update-kernel=ALL --args=\"#{new_resource.arguments.join(' ')}\""
      not_if { on_docker? }
    end
  end
end
