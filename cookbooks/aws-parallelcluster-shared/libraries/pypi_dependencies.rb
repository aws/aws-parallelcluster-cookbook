# frozen_string_literal: true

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

# File of the bundle of Python wheels of the given virtualenv type (cookbook, node, cfn) for this architecture,
# relative to pypi_dependencies_base_url, e.g. x86_64/2026.12.09-a4a58663-cookbook.tgz.
def pypi_dependencies_file(dependency_type)
  "#{node['kernel']['machine']}/#{node['cluster']['pypi_dependencies'][dependency_type]['version']}-#{dependency_type}.tgz"
end

# Expected sha256 of the bundle of the given virtualenv type for this architecture.
def pypi_dependencies_sha256(dependency_type)
  sha256 = node['cluster']['pypi_dependencies'][dependency_type]['sha256'][node['kernel']['machine']]
  raise "No sha256 for the #{dependency_type} PyPI dependencies bundle on #{node['kernel']['machine']}" if sha256.to_s.empty?
  sha256
end
