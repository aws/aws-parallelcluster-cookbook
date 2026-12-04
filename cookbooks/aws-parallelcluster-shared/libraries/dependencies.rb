# frozen_string_literal: true

# Copyright:: 2026 Amazon.com, Inc. or its affiliates. All Rights Reserved.
#
# Licensed under the Apache License, Version 2.0 (the "License"). You may not use this file except in compliance
# with the License. A copy of the License is located at http://aws.amazon.com/apache2.0/
# or in the "LICENSE.txt" file accompanying this file. This file is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES
# OR CONDITIONS OF ANY KIND, express or implied. See the License for the specific language governing permissions and
# limitations under the License.

require 'digest'
require 'yaml'

# Third-party dependencies come from files/dependencies.yaml: what to install (versions, files, checksums).
# The cookbook only knows how to install them. Each entry is loaded as default attributes under
# node['cluster'][<name>], so DevSettings ExtraChefAttributes can replace it, e.g.
#   {"cluster": {"efa": {"version": "1.52.0",
#     "files": [{"download_url": "https://my-host/aws-efa-installer-1.52.0.tar.gz", "sha256": "..."}]}}}
# An override gives the version and every file the node installs (a files list replaces the yaml one).
module ParallelClusterDependencies
  YAML_PATH = ::File.expand_path('../files/dependencies.yaml', __dir__)

  def self.load(path = YAML_PATH)
    YAML.safe_load(::File.read(path)).fetch('dependencies')
  end

  # OS id used by the file selectors in dependencies.yaml.
  def self.os_id(platform, platform_version)
    major = platform_version.to_s.split('.').first
    case platform
    when 'amazon' then 'amzn2023'
    when 'redhat' then "rhel#{major}"
    when 'rocky' then "rocky#{major}"
    when 'ubuntu' then "ubuntu#{platform_version.to_s.delete('.')}"
    else raise "Unsupported platform #{platform} #{platform_version}"
    end
  end

  # The files of a dependency this OS and arch install. A selector (os, arch) missing from a record matches every value.
  def self.select_files(name, entry, os_id, arch)
    raise "Dependency #{name} is not in dependencies.yaml" if entry.nil?
    files = (entry['files'] || []).select do |record|
      (record['os'].nil? || record['os'].include?(os_id)) && (record['arch'].nil? || record['arch'] == arch)
    end
    raise "Dependency #{name} #{entry['version']} has no file for os=#{os_id} arch=#{arch}" if files.empty?
    files
  end

  # Where a node downloads a file from: download_url when set, else pcluster S3 <artifacts_s3_url>/<pcluster_s3_path>.
  def self.file_url(record, artifacts_s3_url)
    return record['download_url'] if record['download_url']
    return "#{artifacts_s3_url}/#{record['pcluster_s3_path']}" if record['pcluster_s3_path']
    raise "Dependency file #{record.to_h} has neither download_url nor pcluster_s3_path"
  end

  def self.file_name(record)
    ::File.basename(record['download_url'] || record['pcluster_s3_path'])
  end

  # An override of the version alone would install the yaml's files under another version label.
  def self.check_override(name, default_entry, entry)
    return if default_entry.nil? || entry['version'] == default_entry['version']
    # Dependencies installed from OS or vendor repositories (e.g. efs) have no files: the version is all there is.
    return if default_entry['files'].to_a.empty?
    return unless entry['files'].to_a.map(&:to_h) == default_entry['files'].to_a.map(&:to_h)
    raise "Dependency #{name}: version #{entry['version']} is overridden without its files. " \
          "Override the files too (download_url and sha256 of each file this node installs)."
  end
end

#
# Recipe and resource helpers
#
# The dependencies.yaml entry of a dependency (named dependency_entry, not dependency, because
# dependency_download has a `dependency` property that would shadow it inside resource blocks).
def dependency_entry(name)
  entry = node['cluster'][name]
  raise "Dependency #{name} is not in dependencies.yaml" if entry.nil? || entry['version'].nil?
  ParallelClusterDependencies.check_override(name, node.default['cluster'][name], entry)
  entry
end

def dependency_version(name)
  dependency_entry(name)['version']
end

def dependency_os_id
  ParallelClusterDependencies.os_id(node['platform'], node['platform_version'])
end

# Every file of a dependency this node installs.
def dependency_files(name)
  ParallelClusterDependencies.select_files(name, dependency_entry(name), dependency_os_id, node['kernel']['machine'])
end

# The file of a dependency that installs one file per node.
def dependency_file(name)
  files = dependency_files(name)
  raise "Dependency #{name}: expected one file for this node, found #{files.size}" unless files.size == 1
  files.first
end

def dependency_file_url(name)
  ParallelClusterDependencies.file_url(dependency_file(name), node['cluster']['artifacts_s3_url'])
end

# File name of a dependency file, e.g. to name the local copy.
def dependency_file_name(name)
  ParallelClusterDependencies.file_name(dependency_file(name))
end
