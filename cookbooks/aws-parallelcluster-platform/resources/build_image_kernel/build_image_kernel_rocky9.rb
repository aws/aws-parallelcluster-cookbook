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

provides :build_image_kernel, platform: 'rocky' do |node|
  node['platform_version'].to_i == 9
end

use 'partial/_build_image_kernel_common.rb'
use 'partial/_build_image_kernel_redhat_based.rb'
use 'partial/_build_image_kernel_rocky.rb'
use 'partial/_build_image_kernel_redhat_9_based.rb'

action_class do
  # Rocky 9 moves the kernel devel packages of the previous minor releases to the AppStream vault
  def vault_repository
    'AppStream'
  end
end
