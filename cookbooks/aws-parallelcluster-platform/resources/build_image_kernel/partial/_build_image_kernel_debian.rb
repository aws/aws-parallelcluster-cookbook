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

action_class do
  def pin_kernel
    # The index inherited from the base AMI can reference package versions already rotated out of the pool
    apt_update 'build_image_kernel' do
      action :update
    end

    package kernel_packages
    lock_packages
  end

  def locked_packages
    %w(linux-aws linux-base linux-headers-aws linux-image-aws) + apt_package_names('linux-modules-extra-aws')
  end

  def kernel_packages
    modules_extra = "linux-modules-extra-#{new_resource.kernel_release}"
    # Kernel 7.0+ has no linux-modules-extra package
    packages = ["linux-headers-#{new_resource.kernel_release}"]
    packages << modules_extra if apt_package_names(modules_extra).include?(modules_extra)
    packages
  end

  # Names of the packages in the apt cache starting with the prefix
  def apt_package_names(prefix)
    shell_out!('apt-cache', 'pkgnames', prefix).stdout.split
  end
end
