require 'spec_helper'

class ConvergeNvidiaCuda
  def self.setup(chef_run, cuda_version: nil)
    chef_run.converge_dsl('aws-parallelcluster-platform') do
      nvidia_cuda 'setup' do
        cuda_version cuda_version unless cuda_version.nil?
        action :setup
      end
    end
  end
end

def cuda_dependency(version)
  {
    'version' => version,
    'files' => [
      { 'vendor_url' => 'https://developer.download.nvidia.com/compute/cuda/local_installers/cuda-repo.rpm',
        'pcluster_s3_path' => 'dependencies/cuda/cuda-repo.rpm', 'sha256' => 'abc' },
    ],
  }
end

def cuda_samples_dependency
  {
    'version' => '1.2',
    'files' => [
      { 'vendor_url' => 'https://github.com/NVIDIA/cuda-samples/archive/refs/tags/v1.2.tar.gz',
        'pcluster_s3_path' => 'dependencies/cuda/samples/v1.2.tar.gz', 'sha256' => 'def' },
    ],
  }
end

describe 'nvidia_cuda helpers' do
  cached(:cuda_version) { '1.2.3' }

  cached(:chef_run) do
    allow_any_instance_of(Object).to receive(:nvidia_enabled?).and_return(false)
    ChefSpec::SoloRunner.new(step_into: ['nvidia_cuda']) do |node|
      node.override['cluster']['cuda'] = cuda_dependency(cuda_version)
      node.override['cluster']['cuda_samples'] = cuda_samples_dependency
    end
  end
  cached(:resource) do
    ConvergeNvidiaCuda.setup(chef_run)
    chef_run.find_resource('nvidia_cuda', 'setup')
  end

  it 'takes the cuda version from dependencies.yaml' do
    expect(resource.cuda_version).to eq(cuda_version)
  end

  it 'computes the cuda major.minor form' do
    expect(resource.cuda_major_minor).to eq('1.2')
  end

  it 'computes the cuda toolkit package name' do
    expect(resource.cuda_toolkit_package).to eq('cuda-toolkit-1-2')
  end

  it 'computes the install dir, samples dir and path' do
    expect(resource.cuda_installation_base_dir).to eq('/usr/local')
    expect(resource.cuda_install_dir).to eq('/usr/local/cuda-1.2')
    expect(resource.cuda_samples_dir).to eq('/usr/local/cuda-1.2/samples')
    expect(resource.cuda_path).to eq('/usr/local/cuda')
  end

  it 'computes the samples archive' do
    expect(resource.cuda_samples_archive).to eq('/tmp/cuda-sample.tar.gz')
  end
end

describe 'nvidia_cuda:setup' do
  for_all_oses do |platform, version|
    cached(:cuda_version) { '1.2.3' }

    context "on #{platform}#{version} when nvidia not enabled" do
      cached(:chef_run) do
        allow_any_instance_of(Object).to receive(:nvidia_enabled?).and_return(false)
        runner = runner(platform: platform, version: version, step_into: ['nvidia_cuda']) do |node|
          node.override['cluster']['cuda'] = cuda_dependency(cuda_version)
          node.override['cluster']['cuda_samples'] = cuda_samples_dependency
        end
        ConvergeNvidiaCuda.setup(runner)
      end

      it 'does not install the cuda toolkit' do
        is_expected.not_to install_package('cuda-toolkit-1-2')
      end
    end

    context "on #{platform}#{version} when cuda is already installed" do
      cached(:chef_run) do
        allow_any_instance_of(Object).to receive(:nvidia_enabled?).and_return(true)
        allow_any_instance_of(Object).to receive(:on_docker?).and_return(false)
        mock_file_exists('/usr/local/cuda', true)
        runner = runner(platform: platform, version: version, step_into: ['nvidia_cuda']) do |node|
          node.override['cluster']['cuda'] = cuda_dependency(cuda_version)
          node.override['cluster']['cuda_samples'] = cuda_samples_dependency
        end
        ConvergeNvidiaCuda.setup(runner)
      end

      it 'skips the entire cuda setup' do
        is_expected.not_to install_package('cuda-toolkit-1-2')
        is_expected.not_to download_dependency_download('cuda_samples')
        is_expected.not_to create_template('/etc/profile.d/cuda.sh')
        is_expected.not_to write_node_attributes('Save cuda and cuda samples versions for InSpec tests')
      end
    end

    context "on #{platform}#{version} when cuda is not yet installed" do
      cached(:chef_run) do
        allow_any_instance_of(Object).to receive(:nvidia_enabled?).and_return(true)
        allow_any_instance_of(Object).to receive(:on_docker?).and_return(false)
        mock_file_exists('/usr/local/cuda', false)
        mock_file_exists('/usr/local/cuda-1.2/samples', false)
        runner = runner(platform: platform, version: version, step_into: ['nvidia_cuda']) do |node|
          node.override['cluster']['cuda'] = cuda_dependency(cuda_version)
          node.override['cluster']['cuda_samples'] = cuda_samples_dependency
        end
        ConvergeNvidiaCuda.setup(runner)
      end
      cached(:node) { chef_run.node }

      it 'sets up nvidia_cuda' do
        is_expected.to setup_nvidia_cuda('setup')
      end

      it 'shares the cuda versions for InSpec' do
        is_expected.to write_node_attributes('Save cuda and cuda samples versions for InSpec tests')
        expect(node['cluster']['nvidia']['cuda']['major_minor_version']).to eq('1.2')
        expect(node['cluster']['nvidia']['cuda_samples_version']).to eq('1.2')
      end

      it 'renders the cuda.sh profile with the cuda path' do
        is_expected.to create_template('/etc/profile.d/cuda.sh').with(
          source: 'nvidia/cuda.sh.erb',
          cookbook: 'aws-parallelcluster-platform',
          variables: { cuda_path: '/usr/local/cuda' }
        )
      end

      it 'downloads and unpacks the cuda samples' do
        is_expected.to download_dependency_download('cuda_samples').with(
          destination: '/tmp/cuda-sample.tar.gz'
        )
        is_expected.to run_bash('cuda.sample install').with(
          creates: '/usr/local/cuda-1.2/samples'
        )
      end

      it 'installs the cuda toolkit via the platform package manager' do
        is_expected.to install_package('cuda-toolkit-1-2').with(
          retries: 3,
          retry_delay: 5
        )
      end
    end
  end
end
