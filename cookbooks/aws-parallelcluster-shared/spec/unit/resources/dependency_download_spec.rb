require 'spec_helper'

class ConvergeDependencyDownload
  def self.download(chef_run, record: nil)
    chef_run.converge_dsl('aws-parallelcluster-shared') do
      dependency_download 'dcgm' do
        file_record record if record
        destination '/tmp/dcgm.rpm'
      end
    end
  end
end

describe 'dependency_download' do
  mirrored = { 'os' => %w(rhel9 rocky9), 'arch' => 'x86_64', 'vendor_url' => 'https://upstream/core.rpm',
               'pcluster_s3_path' => 'dependencies/nvidia_dcgm/rhel9/core.rpm', 'sha256' => 'aa' }
  second = { 'os' => %w(rhel9 rocky9), 'arch' => 'x86_64', 'vendor_url' => 'https://upstream/cuda.rpm',
             'pcluster_s3_path' => 'dependencies/nvidia_dcgm/rhel9/cuda.rpm', 'sha256' => 'cc' }
  direct = { 'os' => %w(amzn2023), 'arch' => 'x86_64', 'vendor_url' => 'https://upstream/al.rpm',
             'download_url' => 'https://upstream/al.rpm', 'sha256' => 'bb' }
  dcgm = { 'version' => '4.6.0-1', 'files' => [mirrored, direct] }

  context 'from an https mirror' do
    cached(:chef_run) do
      runner(platform: 'rocky', version: '9', step_into: ['dependency_download']) do |node|
        node.automatic['kernel']['machine'] = 'x86_64'
        node.override['cluster']['artifacts_s3_url'] = 'https://us-east-1-aws-parallelcluster.s3.amazonaws.com/archives'
        node.override['cluster']['dcgm'] = dcgm
      end
    end

    before { ConvergeDependencyDownload.download(chef_run) }

    it 'downloads the mirrored file and checks its sha256' do
      is_expected.to create_remote_file('/tmp/dcgm.rpm').with(
        source: 'https://us-east-1-aws-parallelcluster.s3.amazonaws.com/archives/dependencies/nvidia_dcgm/rhel9/core.rpm',
        checksum: 'aa'
      )
    end
  end

  context 'a file with download_url' do
    cached(:chef_run) do
      runner(platform: 'amazon', version: '2023', step_into: ['dependency_download']) do |node|
        node.automatic['kernel']['machine'] = 'x86_64'
        node.override['cluster']['dcgm'] = dcgm
      end
    end

    before { ConvergeDependencyDownload.download(chef_run) }

    it 'downloads from download_url' do
      is_expected.to create_remote_file('/tmp/dcgm.rpm').with(source: 'https://upstream/al.rpm', checksum: 'bb')
    end
  end

  context 'an override with download_url and no sha256' do
    cached(:chef_run) do
      runner(platform: 'amazon', version: '2023', step_into: ['dependency_download']) do |node|
        node.automatic['kernel']['machine'] = 'x86_64'
        node.override['cluster']['dcgm'] = { 'version' => '4.9.0-1',
                                             'files' => [{ 'download_url' => 'https://my-mirror/core.rpm' }] }
      end
    end

    before { ConvergeDependencyDownload.download(chef_run) }

    it 'downloads it without a checksum' do
      is_expected.to create_remote_file('/tmp/dcgm.rpm').with(source: 'https://my-mirror/core.rpm', checksum: nil)
    end
  end

  context 'a file from our buckets without sha256' do
    cached(:chef_run) do
      runner(platform: 'rocky', version: '9', step_into: ['dependency_download']) do |node|
        node.automatic['kernel']['machine'] = 'x86_64'
        node.override['cluster']['dcgm'] = { 'version' => '4.6.0-1', 'files' => [mirrored.merge('sha256' => nil)] }
      end
    end

    it 'fails' do
      expect { ConvergeDependencyDownload.download(chef_run) }.to raise_error(/no sha256 for core.rpm/)
    end
  end

  context 'one of several files of the node' do
    cached(:chef_run) do
      runner(platform: 'rocky', version: '9', step_into: ['dependency_download']) do |node|
        node.automatic['kernel']['machine'] = 'x86_64'
        node.override['cluster']['artifacts_s3_url'] = 'https://mirror/archives'
        node.override['cluster']['dcgm'] = { 'version' => '4.6.0-1', 'files' => [mirrored, second] }
      end
    end

    before { ConvergeDependencyDownload.download(chef_run, record: second) }

    it 'downloads the given file' do
      is_expected.to create_remote_file('/tmp/dcgm.rpm').with(source: 'https://mirror/archives/dependencies/nvidia_dcgm/rhel9/cuda.rpm', checksum: 'cc')
    end
  end

  context 'from the private test bucket' do
    cached(:chef_run) do
      runner(platform: 'redhat', version: '9', step_into: ['dependency_download']) do |node|
        node.automatic['kernel']['machine'] = 'x86_64'
        node.override['cluster']['artifacts_s3_url'] = 's3://test-bucket/archives'
        node.override['cluster']['dcgm'] = dcgm
      end
    end

    before { ConvergeDependencyDownload.download(chef_run) }

    it 'downloads with the AWS CLI and checks the sha256' do
      is_expected.to run_execute('download s3://test-bucket/archives/dependencies/nvidia_dcgm/rhel9/core.rpm').with(
        command: '/usr/local/bin/aws s3 cp --only-show-errors --region us-east-1 '\
                 's3://test-bucket/archives/dependencies/nvidia_dcgm/rhel9/core.rpm /tmp/dcgm.rpm'
      )
      is_expected.to run_ruby_block('check the sha256 of /tmp/dcgm.rpm')
      is_expected.not_to create_remote_file('/tmp/dcgm.rpm')
    end
  end
end
