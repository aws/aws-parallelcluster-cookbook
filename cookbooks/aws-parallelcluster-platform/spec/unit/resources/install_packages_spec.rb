require 'spec_helper'

class ConvergeInstallPackages
  def self.setup(chef_run)
    chef_run.converge_dsl('aws-parallelcluster-platform') do
      install_packages 'setup' do
        action :setup
      end
    end
  end

  def self.install_build_image_prerequisites(chef_run)
    chef_run.converge_dsl('aws-parallelcluster-platform') do
      install_packages 'build image prerequisites' do
        action :install_build_image_prerequisites
      end
    end
  end

  def self.upgrade_ca_certificates(chef_run)
    chef_run.converge_dsl('aws-parallelcluster-platform') do
      install_packages 'upgrade ca-certificates' do
        action :upgrade_ca_certificates
      end
    end
  end
end

describe 'install_packages:setup' do
  for_all_oses do |platform, version|
    context "on #{platform}#{version}" do
      cached(:default_packages) { %w(package1 package2) }
      cached(:kernel_release) { 'kernel_release.x86_64' }
      cached(:chef_run) do
        stubs_for_resource('install_packages') do |res|
          allow(res).to receive(:default_packages).and_return(default_packages)
        end
        runner = runner(platform: platform, version: version, step_into: ['install_packages']) do |node|
          node.automatic['kernel']['release'] = kernel_release
        end
        ConvergeInstallPackages.setup(runner)
      end
      cached(:node) { chef_run.node }

      it 'sets up node packages' do
        is_expected.to setup_install_packages('setup')
        is_expected.to install_install_packages('default')
      end

      if %w(amazon centos redhat rocky).include?(platform)
        if platform == 'amazon'
          it 'installs default packages' do
            is_expected.to install_package(default_packages)
              .with(retries: 10)
              .with(retry_delay: 5)
              .with(flush_cache: { before: true })
          end
        else
          it 'installs default packages via robust_package' do
            is_expected.to install_robust_package('install_packages default')
              .with(packages: default_packages)
          end
        end

      elsif platform == 'ubuntu'
        it 'installs base packages via robust_package' do
          is_expected.to install_robust_package('install_packages default')
            .with(packages: default_packages)
        end

      else
        pending "Implement for #{platform}"
      end
    end
  end
end

describe 'install_packages:install_build_image_prerequisites' do
  for_all_oses do |platform, version|
    context "on #{platform}#{version}" do
      cached(:default_packages) { %w(package1 package2) }
      cached(:chef_run) do
        stubs_for_resource('install_packages') do |res|
          allow(res).to receive(:default_packages).and_return(default_packages)
        end
        ConvergeInstallPackages.install_build_image_prerequisites(
          runner(platform: platform, version: version, step_into: ['install_packages'])
        )
      end

      it 'installs the build-image prerequisites' do
        is_expected.to install_build_image_prerequisites_install_packages('build image prerequisites')
      end

      if platform == 'ubuntu'
        it 'cleans and refreshes the package index' do
          is_expected.to run_execute('apt-get clean')
          is_expected.to update_apt_update('build_image_prerequisites')
        end

        it 'installs the prerequisites via robust_package' do
          is_expected.to install_robust_package('build image prerequisites')
            .with(packages: %w(build-essential wget jq))
        end
      else
        it 'installs the development group' do
          is_expected.to run_execute('yum -y groupinstall development').with(retries: 10, retry_delay: 5)
        end

        it 'installs the prerequisites via robust_package' do
          is_expected.to install_robust_package('build image prerequisites')
            .with(packages: %w(wget jq))
        end
      end

      it 'does not install the default packages' do
        is_expected.not_to install_install_packages('default')
        is_expected.not_to install_robust_package('install_packages default')
        is_expected.not_to install_package(default_packages)
      end
    end
  end
end

describe 'install_packages:upgrade_ca_certificates' do
  for_all_oses do |platform, version|
    [true, false].each do |installed|
      context "on #{platform}#{version} when ca-certificates is #{installed ? '' : 'not '}installed" do
        let(:chef_run) do
          stubs_for_provider('install_packages[upgrade ca-certificates]') do |provider|
            # Stubbing shell_out with the exact command checks that the platform-specific package_installed? is used:
            # any other command raises an unexpected arguments error
            if platform == 'ubuntu'
              allow(provider).to receive(:shell_out).with('dpkg-query', '-W', '--showformat=${Status}', 'ca-certificates')
                                                    .and_return(double(stdout: installed ? 'install ok installed' : ''))
            else
              allow(provider).to receive(:shell_out).with('rpm', '-q', 'ca-certificates')
                                                    .and_return(double(exitstatus: installed ? 0 : 1))
            end
          end
          ConvergeInstallPackages.upgrade_ca_certificates(runner(platform: platform, version: version, step_into: ['install_packages']))
        end

        if installed
          it 'upgrades ca-certificates with retries' do
            is_expected.to upgrade_package('ca-certificates').with(retries: 10, retry_delay: 5)
          end

          it 'does not install the default packages' do
            is_expected.not_to install_install_packages('default')
            expect(chef_run.find_resources(:robust_package)).to be_empty
            expect(chef_run.find_resources(:package).map(&:name)).to eq(['ca-certificates'])
          end

          if platform == 'ubuntu'
            it 'refreshes the package index if stale' do
              is_expected.to periodic_apt_update('ca_certificates')
            end
          end
        else
          it 'fails as ca-certificates is not installed' do
            expect { chef_run }.to raise_error(RuntimeError, /ca-certificates is not installed/)
          end
        end
      end
    end
  end
end
