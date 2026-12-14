# frozen_string_literal: true

# Copyright:: 2026 Amazon.com, Inc. and its affiliates. All Rights Reserved.
#
# Licensed under the Apache License, Version 2.0 (the "License"). You may not use this file except in compliance with the
# License. A copy of the License is located at
#
# http://aws.amazon.com/apache2.0/
#
# or in the "LICENSE.txt" file accompanying this file. This file is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES
# OR CONDITIONS OF ANY KIND, express or implied. See the License for the specific language governing permissions and
# limitations under the License.

require 'spec_helper'

# http_parser is only installed on AL2023 via slurm_dependencies_alinux2023
describe 'aws-parallelcluster-slurm http_parser download' do
  context "on amazon 2023" do
    cached(:cluster_sources_dir) { '/fake/sources/dir' }
    cached(:http_parser_version) { 'fake_http_parser_version' }
    cached(:chef_run) do
      test_runner = runner(platform: 'amazon', version: '2023', step_into: ['slurm_dependencies']) do |node|
        node.override['cluster']['sources_dir'] = cluster_sources_dir
        node.override['cluster']['http_parser'] = {
          'version' => http_parser_version,
          'files' => [{ 'os' => %w(amzn2023), 'vendor_url' => "https://github.com/nodejs/http-parser/archive/refs/tags/v#{http_parser_version}.tar.gz",
                        'pcluster_s3_path' => "dependencies/http_parser/v#{http_parser_version}.tar.gz", 'sha256' => 'abc' }],
        }
      end
      test_runner.converge_dsl('aws-parallelcluster-slurm') do
        slurm_dependencies 'install' do
          action :install_extra_dependencies
        end
      end
    end

    it 'downloads http_parser from dependencies.yaml' do
      is_expected.to download_dependency_download('http_parser').with(
        destination: "#{cluster_sources_dir}/http-parser-#{http_parser_version}.tar.gz"
      )
    end
  end
end
