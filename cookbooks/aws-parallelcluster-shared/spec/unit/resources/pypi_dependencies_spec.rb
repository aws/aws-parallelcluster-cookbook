require 'spec_helper'

class ConvergePypiDependencies
  def self.download(chef_run, dependency_type, destination)
    chef_run.converge_dsl('aws-parallelcluster-shared') do
      pypi_dependencies dependency_type do
        destination destination
      end
    end
  end
end

describe 'pypi_dependencies' do
  cached(:destination) { '/opt/parallelcluster/cookbook-dependencies.tgz' }
  cached(:package_file) { 'x86_64/2026.12.09-a4a58663-cookbook.tgz' }
  cached(:sha256) { '7e6046536242898b4957b0e41456bc306fc8f073b1eeec828c528086004caccf' }
  cached(:region) { 'eu-west-1' }
  cached(:artifacts_s3_url) { 'https://eu-west-1-bucket.example.com/archives' }

  def build_runner(base_url, machine: 'x86_64')
    ChefSpec::SoloRunner.new(step_into: ['pypi_dependencies']) do |node|
      node.override['cluster']['region'] = region
      node.override['cluster']['python-major-minor-version'] = '3.14'
      node.automatic['kernel']['machine'] = machine
      node.override['cluster']['artifacts_s3_url'] = artifacts_s3_url
      node.override['cluster']['pypi_dependencies_base_url'] = base_url unless base_url.nil?
    end
  end

  context 'with the default base URL' do
    cached(:chef_run) do
      ConvergePypiDependencies.download(build_runner(nil), 'cookbook', destination)
    end

    it 'downloads the pinned bundle and checks its sha256, without falling back to other bundles' do
      is_expected.to create_if_missing_remote_file(destination).with(
        source: ["#{artifacts_s3_url}/dependencies/PyPi/py3.14/#{package_file}"],
        checksum: sha256,
        mode: '0644',
        retries: 3,
        retry_delay: 5
      )
    end

    it 'does not use the AWS CLI' do
      is_expected.not_to run_execute(/^download cookbook dependencies from/)
    end
  end

  context 'with an S3 base URL' do
    cached(:base_url) { 's3://jenkins-bucket/pypi-dependencies/cookbook-ref-node-ref' }
    cached(:chef_run) do
      ConvergePypiDependencies.download(build_runner(base_url), 'cookbook', destination)
    end

    it 'downloads the bundle with the AWS CLI and checks its sha256 before moving it to the destination' do
      is_expected.to run_execute("download cookbook dependencies from #{base_url}").with(
        command: "/usr/local/bin/aws s3 cp --region #{region} #{base_url}/#{package_file} #{destination}.download" \
                 " && echo '#{sha256}  #{destination}.download' | sha256sum --check --strict" \
                 " && mv #{destination}.download #{destination}",
        retries: 3,
        retry_delay: 5,
        creates: destination
      )
    end

    it 'does not use remote_file' do
      is_expected.not_to create_if_missing_remote_file(destination)
    end
  end

  context 'on aarch64' do
    cached(:chef_run) do
      ConvergePypiDependencies.download(build_runner(nil, machine: 'aarch64'), 'node', destination)
    end

    it 'downloads the bundle of the architecture with its sha256' do
      is_expected.to create_if_missing_remote_file(destination).with(
        source: ["#{artifacts_s3_url}/dependencies/PyPi/py3.14/aarch64/2026.12.09-e304d90b-node.tgz"],
        checksum: '73976f217c7b05747fc1a52570d3da7fa4003ebc87304b9ad4ea2e2fe95d6b7f'
      )
    end
  end

  context 'without a sha256 for the architecture' do
    it 'fails' do
      runner = build_runner(nil)
      runner.node.override['cluster']['pypi_dependencies']['cfn']['sha256'] = { 'x86_64' => '' }
      expect { ConvergePypiDependencies.download(runner, 'cfn', destination) }
        .to raise_error(/No sha256 for the cfn PyPI dependencies bundle on x86_64/)
    end
  end
end
