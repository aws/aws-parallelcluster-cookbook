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
