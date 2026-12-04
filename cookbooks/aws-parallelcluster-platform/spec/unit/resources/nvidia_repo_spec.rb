require 'spec_helper'

class ConvergeNvidiaRepo
  def self.add_driver_repo(chef_run)
    chef_run.converge_dsl('aws-parallelcluster-platform') do
      nvidia_repo 'add_driver_repo' do
        action :add_driver_repo
      end
    end
  end

  def self.add_cuda_repo(chef_run)
    chef_run.converge_dsl('aws-parallelcluster-platform') do
      nvidia_repo 'add_cuda_repo' do
        action :add_cuda_repo
      end
    end
  end

  def self.remove_driver_repo(chef_run)
    chef_run.converge_dsl('aws-parallelcluster-platform') do
      nvidia_repo 'remove_driver_repo' do
        action :remove_driver_repo
      end
    end
  end

  def self.remove_cuda_repo(chef_run)
    chef_run.converge_dsl('aws-parallelcluster-platform') do
      nvidia_repo 'remove_cuda_repo' do
        action :remove_cuda_repo
      end
    end
  end
end

# Fake local-repo files: the resource takes the file from dependencies.yaml and reads the package name from it.
def nvidia_repo_file(name, debian)
  debian ? "#{name}_amd64.deb" : "#{name}.x86_64.rpm"
end

def nvidia_repo_dependencies(node, debian)
  %w(nvidia_driver cuda).each do |dependency|
    file = nvidia_repo_file("#{dependency}-local-repo", debian)
    node.override['cluster'][dependency] = {
      'version' => '1.2.3',
      'files' => [{ 'vendor_url' => "https://developer.download.nvidia.com/#{file}", 'pcluster_s3_path' => "dependencies/#{dependency}/#{file}",
                    'sha256' => 'abc' }],
    }
  end
end

{
  'driver' => { action: :add_driver_repo, dependency: 'nvidia_driver', skip_file: '/usr/bin/nvidia-smi',
                run_state: 'nvidia_driver_repo_added', name_key: 'nvidia_driver_repo_package', other: 'cuda' },
  'cuda' => { action: :add_cuda_repo, dependency: 'cuda', skip_file: '/usr/local/cuda',
              run_state: 'nvidia_cuda_repo_added', name_key: 'nvidia_cuda_repo_package', other: 'nvidia_driver' },
}.each do |repo, cfg|
  describe "nvidia_repo:#{cfg[:action]}" do
    for_all_oses do |platform, version|
      context "on #{platform}#{version}" do
        cached(:sources_dir) { '/fake/sources' }
        cached(:debian?) { platform == 'ubuntu' }
        cached(:repo_file) { nvidia_repo_file("#{cfg[:dependency]}-local-repo", debian?) }
        cached(:repo_path) { "#{sources_dir}/#{repo_file}" }

        cached(:chef_run) do
          allow_any_instance_of(Object).to receive(:nvidia_enabled?).and_return(true)
          allow_any_instance_of(Object).to receive(:on_docker?).and_return(false)
          mock_file_exists(cfg[:skip_file], false)
          runner = runner(platform: platform, version: version, step_into: ['nvidia_repo']) do |node|
            nvidia_repo_dependencies(node, platform == 'ubuntu')
            node.override['cluster']['sources_dir'] = sources_dir
          end
          repo == 'driver' ? ConvergeNvidiaRepo.add_driver_repo(runner) : ConvergeNvidiaRepo.add_cuda_repo(runner)
        end

        it "downloads the #{repo} local-repo installer from dependencies.yaml" do
          is_expected.to download_dependency_download(cfg[:dependency]).with(destination: repo_path)
          is_expected.not_to download_dependency_download(cfg[:other])
        end

        it 'reads the package name from the downloaded file' do
          is_expected.to run_ruby_block("Read the package name of #{repo_file}")
        end

        if platform == 'ubuntu'
          it 'installs the local-repo deb, enrolls its key and refreshes apt' do
            is_expected.to install_dpkg_package("Install #{repo_file}").with(source: repo_path)
            is_expected.to run_execute("Install keyring of #{repo_file}")
            is_expected.to update_apt_update('Update apt cache for NVIDIA local repos')
          end
        else
          it 'installs the local-repo rpm and refreshes the dnf cache' do
            is_expected.to install_rpm_package("Install #{repo_file}").with(source: repo_path)
            is_expected.to run_execute('Refresh dnf metadata for NVIDIA local repos').with(command: 'dnf clean all')
            is_expected.to flush_cache_dnf_package('Update dnf cache for NVIDIA local repos')
          end
        end

        it "records that this run added the #{repo} repo" do
          expect(chef_run.node.run_state[cfg[:run_state]]).to be(true)
        end
      end
    end
  end

  describe "nvidia_repo:#{cfg[:action]} skip conditions" do
    def converge_add(cfg, nvidia_enabled:, on_docker:, installed:)
      allow_any_instance_of(Object).to receive(:nvidia_enabled?).and_return(nvidia_enabled)
      allow_any_instance_of(Object).to receive(:on_docker?).and_return(on_docker)
      mock_file_exists(cfg[:skip_file], installed)
      runner = runner(platform: 'amazon', version: '2023', step_into: ['nvidia_repo']) do |node|
        nvidia_repo_dependencies(node, false)
      end
      cfg[:action] == :add_driver_repo ? ConvergeNvidiaRepo.add_driver_repo(runner) : ConvergeNvidiaRepo.add_cuda_repo(runner)
    end

    {
      'nvidia is not enabled' => { nvidia_enabled: false, on_docker: false, installed: false },
      'on docker' => { nvidia_enabled: true, on_docker: true, installed: false },
      "#{repo} is already installed" => { nvidia_enabled: true, on_docker: false, installed: true },
    }.each do |condition, args|
      context "when #{condition}" do
        cached(:converged) { converge_add(cfg, **args) }

        it "does not add the #{repo} repo" do
          expect(converged).not_to download_dependency_download(cfg[:dependency])
          expect(converged).not_to install_rpm_package(/local-repo/)
        end
      end
    end
  end

  describe "nvidia_repo:remove_#{repo}_repo" do
    for_all_oses do |platform, version|
      context "on #{platform}#{version}" do
        cached(:sources_dir) { '/fake/sources' }
        cached(:debian?) { platform == 'ubuntu' }
        cached(:repo_file) { nvidia_repo_file("#{cfg[:dependency]}-local-repo", debian?) }
        cached(:other_file) { nvidia_repo_file("#{cfg[:other]}-local-repo", debian?) }

        context "when this run added the #{repo} repo" do
          cached(:chef_run) do
            runner = runner(platform: platform, version: version, step_into: ['nvidia_repo']) do |node|
              nvidia_repo_dependencies(node, platform == 'ubuntu')
              node.override['cluster']['sources_dir'] = sources_dir
            end
            runner.node.run_state[cfg[:run_state]] = true
            runner.node.run_state[cfg[:name_key]] = 'the-local-repo-package'
            repo == 'driver' ? ConvergeNvidiaRepo.remove_driver_repo(runner) : ConvergeNvidiaRepo.remove_cuda_repo(runner)
          end

          it 'removes the local-repo package and deletes the installer' do
            if debian?
              is_expected.to purge_package("Remove #{repo_file}").with(package_name: 'the-local-repo-package')
            else
              is_expected.to remove_package("Remove #{repo_file}").with(package_name: 'the-local-repo-package')
            end
            is_expected.to delete_file("#{sources_dir}/#{repo_file}")
          end

          it 'does not touch the other local repo' do
            is_expected.not_to remove_package("Remove #{other_file}")
            is_expected.not_to purge_package("Remove #{other_file}")
          end

          it 'refreshes the package manager metadata after removal' do
            if debian?
              is_expected.to update_apt_update('Refresh apt metadata after removing NVIDIA local repos')
            else
              is_expected.to run_execute('Refresh dnf metadata after removing NVIDIA local repos').with(command: 'dnf clean all')
            end
          end
        end

        context "when this run did not add the #{repo} repo" do
          cached(:chef_run) do
            runner = runner(platform: platform, version: version, step_into: ['nvidia_repo']) do |node|
              nvidia_repo_dependencies(node, platform == 'ubuntu')
            end
            repo == 'driver' ? ConvergeNvidiaRepo.remove_driver_repo(runner) : ConvergeNvidiaRepo.remove_cuda_repo(runner)
          end

          it 'removes nothing' do
            is_expected.not_to remove_package("Remove #{repo_file}")
            is_expected.not_to purge_package("Remove #{repo_file}")
          end

          it 'does not refresh the package manager metadata' do
            is_expected.not_to update_apt_update('Refresh apt metadata after removing NVIDIA local repos')
            is_expected.not_to run_execute('Refresh dnf metadata after removing NVIDIA local repos')
          end
        end
      end
    end
  end
end

describe 'nvidia_repo: package name of the local-repo file' do
  [%w(amazon 2023 rpm), %w(ubuntu 22.04 deb)].each do |platform, version, kind|
    context "on #{platform}#{version}" do
      cached(:repo_file) { nvidia_repo_file('nvidia_driver-local-repo', kind == 'deb') }
      cached(:chef_run) do
        allow_any_instance_of(Object).to receive(:nvidia_enabled?).and_return(true)
        allow_any_instance_of(Object).to receive(:on_docker?).and_return(false)
        mock_file_exists('/usr/bin/nvidia-smi', false)
        stubs_for_provider('nvidia_repo[add_driver_repo]') do |provider|
          expected_command = if kind == 'deb'
                               ['dpkg-deb', '--field', "/fake/sources/#{repo_file}", 'Package']
                             else
                               ['rpm', '-qp', '--queryformat', '%{NAME}', "/fake/sources/#{repo_file}"]
                             end
          allow(provider).to receive_shell_out(*expected_command, stdout: "nvidia-driver-local-repo-x-1.2.3\n")
        end
        runner = runner(platform: platform, version: version, step_into: ['nvidia_repo']) do |node|
          nvidia_repo_dependencies(node, kind == 'deb')
          node.override['cluster']['sources_dir'] = '/fake/sources'
        end
        ConvergeNvidiaRepo.add_driver_repo(runner)
      end

      it 'is read with the package tool and saved for the install and the removal' do
        chef_run.ruby_block("Read the package name of #{repo_file}").block.call
        expect(chef_run.node.run_state['nvidia_driver_repo_package']).to eq('nvidia-driver-local-repo-x-1.2.3')
      end
    end
  end
end
