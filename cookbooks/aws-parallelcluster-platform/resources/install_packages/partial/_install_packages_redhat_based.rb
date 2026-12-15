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

# Shared by Amazon Linux 2023, RHEL 8+ and Rocky 8+ (platforms 'amazon', 'redhat' and 'rocky')
action_class do
  def prepare_build_image_prerequisites
    execute 'yum -y groupinstall development' do
      retries 10
      retry_delay 5
    end
  end
end
