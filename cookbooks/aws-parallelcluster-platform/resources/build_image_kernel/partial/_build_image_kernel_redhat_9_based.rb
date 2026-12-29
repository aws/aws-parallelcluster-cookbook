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
  def kernel_package_suffixes
    %w(headers devel modules-extra devel-matched)
  end

  def pin_releasever?
    true
  end

  def pin_releasever
    # Keep the releasever set on the base AMI
    return if ::File.exist?(releasever_file)

    # Written before the releasever, so that a failed run never leaves the releasever pinned without the marker
    file releasever_marker do
      content "yes\n"
    end

    file releasever_file do
      content "#{version_id}\n"
    end

    execute 'yum clean all'
  end
end
