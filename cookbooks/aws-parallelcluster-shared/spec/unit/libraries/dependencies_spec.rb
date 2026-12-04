require 'spec_helper'
require_relative '../../../libraries/dependencies'

describe ParallelClusterDependencies do
  let(:entry) do
    {
      'version' => '4.6.0-1',
      'files' => [
        { 'os' => %w(rhel8 rocky8), 'arch' => 'x86_64', 'pcluster_s3_path' => 'p/el8-x86-core.rpm' },
        { 'os' => %w(rhel8 rocky8), 'arch' => 'x86_64', 'pcluster_s3_path' => 'p/el8-x86-cuda.rpm' },
        { 'os' => %w(rhel8 rocky8), 'arch' => 'aarch64', 'pcluster_s3_path' => 'p/el8-arm-core.rpm' },
        { 'os' => %w(ubuntu2204), 'download_url' => 'https://upstream/u2204.deb' },
      ],
    }
  end

  it 'maps platforms to OS ids' do
    expect(described_class.os_id('amazon', '2023')).to eq('amzn2023')
    expect(described_class.os_id('redhat', '8.10')).to eq('rhel8')
    expect(described_class.os_id('rocky', '9.6')).to eq('rocky9')
    expect(described_class.os_id('ubuntu', '24.04')).to eq('ubuntu2404')
  end

  it 'selects every file of the OS and arch' do
    expect(described_class.select_files('dcgm', entry, 'rocky8', 'x86_64').map { |f| f['pcluster_s3_path'] })
      .to eq(%w(p/el8-x86-core.rpm p/el8-x86-cuda.rpm))
    expect(described_class.select_files('dcgm', entry, 'rocky8', 'aarch64').size).to eq(1)
    expect(described_class.select_files('dcgm', entry, 'ubuntu2204', 'aarch64').first['download_url']).to eq('https://upstream/u2204.deb')
  end

  it 'fails when no file matches or the dependency is missing' do
    expect { described_class.select_files('dcgm', entry, 'rhel9', 'x86_64') }.to raise_error(/no file for os=rhel9/)
    expect { described_class.select_files('missing', nil, 'rhel8', 'x86_64') }.to raise_error(/not in dependencies.yaml/)
  end

  it 'downloads from download_url when set, else from pcluster S3' do
    expect(described_class.file_url({ 'pcluster_s3_path' => 'dependencies/x.tgz', 'download_url' => 'https://mine/x.tgz' }, 's3://bucket/archives'))
      .to eq('https://mine/x.tgz')
    expect(described_class.file_url({ 'pcluster_s3_path' => 'dependencies/x.tgz', 'vendor_url' => 'https://up/x.tgz' }, 's3://bucket/archives'))
      .to eq('s3://bucket/archives/dependencies/x.tgz')
    expect { described_class.file_url({ 'vendor_url' => 'https://up/x.tgz' }, 's3://bucket/archives') }
      .to raise_error(/neither download_url nor pcluster_s3_path/)
  end

  it 'names files after their download location' do
    expect(described_class.file_name({ 'pcluster_s3_path' => 'dependencies/slurm/slurm-25.11.9.tar.bz2' })).to eq('slurm-25.11.9.tar.bz2')
    expect(described_class.file_name({ 'download_url' => 'https://mine/a.tgz', 'pcluster_s3_path' => 'p/b.tgz' })).to eq('a.tgz')
  end

  it 'rejects a version override without its files' do
    default = { 'version' => '1.51.0', 'files' => [{ 'pcluster_s3_path' => 'a' }] }
    expect { described_class.check_override('efa', default, default) }.not_to raise_error
    expect { described_class.check_override('efa', default, { 'version' => '1.52.0', 'files' => default['files'] }) }
      .to raise_error(/version 1.52.0 is overridden without its files/)
    expect { described_class.check_override('efa', default, { 'version' => '1.52.0', 'files' => [{ 'download_url' => 'b' }] }) }
      .not_to raise_error
    expect { described_class.check_override('efa', nil, { 'version' => '1.52.0' }) }.not_to raise_error
    # Dependencies installed from repositories (e.g. efs) have no files: overriding the version is enough.
    expect { described_class.check_override('efs', { 'version' => '3.4.0', 'files' => [] }, { 'version' => '3.5.0', 'files' => [] }) }
      .not_to raise_error
  end

  it 'loads the cookbook yaml' do
    deps = described_class.load
    expect(deps).to include('slurm', 'libjwt', 'cuda_samples')
    deps.each_value { |dep| expect(dep['version']).to be_a(String) }
  end
end
