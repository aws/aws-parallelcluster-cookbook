require 'spec_helper'

class ConvergeBuildImageKernel
  def self.pin(chef_run)
    chef_run.converge_dsl('aws-parallelcluster-platform') do
      build_image_kernel 'pin'
    end
  end

  def self.unpin(chef_run)
    chef_run.converge_dsl('aws-parallelcluster-platform') do
      build_image_kernel 'unpin' do
        action :unpin
      end
    end
  end
end

KERNEL_MARKER = '/opt/parallelcluster/pin_kernel'.freeze

# Expected values on the yum based OSes: [kernel release, kernel packages prefix, version id]
YUM_CASES = {
  %w(amazon 2023) => [['6.1.61-85.141.amzn2023.x86_64', 'kernel', '2023'], ['6.12.40-63.114.amzn2023.x86_64', 'kernel6.12', '2023']],
  %w(redhat 8) => [['4.18.0-553.el8_10.x86_64', 'kernel', '8.10']],
  %w(rocky 8) => [['4.18.0-553.el8_10.x86_64', 'kernel', '8.10']],
  %w(redhat 9) => [['5.14.0-427.13.1.el9_4.x86_64', 'kernel', '9.4']],
  %w(rocky 9) => [['5.14.0-427.13.1.el9_4.x86_64', 'kernel', '9.4']],
}.freeze

def yum_kernel_packages(version, prefix, kernel_release)
  suffixes = %w(headers devel modules-extra)
  suffixes << 'devel-matched' if version.to_i == 9
  suffixes.map { |suffix| "#{prefix}-#{suffix}-#{kernel_release}" }
end

def yum_locked_packages(platform, prefix)
  release_packages = { 'redhat' => %w(redhat-release), 'rocky' => %w(rocky-release rocky-repos) }.fetch(platform, [])
  [prefix, "#{prefix}-core", "#{prefix}-modules", "#{prefix}-modules-extra"] + release_packages
end

shared_examples 'locks the packages' do
  it 'writes the marker for :unpin, then locks the packages' do
    is_expected.to create_file(KERNEL_MARKER).with(content: "yes\n", mode: '0644')
    locked_packages.each { |package_name| is_expected.to lock_package_lock(package_name) }
    expect(chef_run.find_resources(:package_lock).map(&:name)).to eq(locked_packages)
    resources = chef_run.resource_collection.map(&:to_s)
    expect(resources.index("file[#{KERNEL_MARKER}]")).to be < resources.index("package_lock[#{locked_packages.first}]")
  end
end

describe 'build_image_kernel:pin' do
  YUM_CASES.each do |(platform, version), cases|
    cases.each do |kernel_release, prefix, version_id|
      # Where the kernel packages are found. Rocky tries the enabled repositories, then the vault repositories, then the vault rpm.
      sources = platform == 'rocky' ? %w(repositories vault_repositories vault_rpm) : %w(repositories)
      sources.each do |source|
        context "on #{platform}#{version} with kernel #{kernel_release} when the kernel packages are in the #{source}" do
          cached(:repo_files) { %w(/etc/yum.repos.d/rocky.repo /etc/yum.repos.d/rocky-extras.repo) }
          cached(:kernel_packages) { yum_kernel_packages(version, prefix, kernel_release) }
          cached(:locked_packages) { yum_locked_packages(platform, prefix) }
          cached(:chef_run) do
            # The installed checks run in order: vault edit per repo file, vault repositories, rpm directory, rpm download, rpm install.
            # The package is installed once the step of the source has run, i.e. after the guards before it.
            guards_before_installed = { 'repositories' => 0, 'vault_repositories' => repo_files.size + 1, 'vault_rpm' => Float::INFINITY }[source]
            checks = Hash.new(0)
            # package_installed? is a shared helper: the guards call it on the resources declared by build_image_kernel
            allow_any_instance_of(Object).to receive(:package_installed?) do |_instance, kernel_package|
              (checks[kernel_package] += 1) > guards_before_installed
            end
            allow(Dir).to receive(:glob).and_call_original
            allow(Dir).to receive(:glob).with('/etc/yum.repos.d/*.repo').and_return(repo_files)
            allow(::File).to receive(:exist?).and_call_original
            allow(::File).to receive(:exist?).with('/etc/yum/vars/releasever').and_return(false)
            runner = runner(platform: platform, version: version, step_into: ['build_image_kernel']) do |node|
              node.automatic['kernel']['release'] = kernel_release
              node.automatic['kernel']['machine'] = 'x86_64'
              node.automatic['os_release']['version_id'] = version_id
            end
            ConvergeBuildImageKernel.pin(runner)
          end

          it 'pins the kernel' do
            is_expected.to pin_build_image_kernel('pin')
          end

          if platform == 'rocky'
            it "installs the kernel packages from the #{source}" do
              vault_repository = version.to_i == 9 ? 'AppStream' : 'BaseOS'
              # Each step runs until one installs the package; the two repository attempts may fail
              steps = {
                'repositories' => lambda do |kernel_package|
                  install_package("#{kernel_package} from the enabled repositories").with(package_name: kernel_package, ignore_failure: true)
                end,
                'vault_repositories' => lambda do |kernel_package|
                  install_package("#{kernel_package} from the vault repositories").with(package_name: kernel_package, ignore_failure: true)
                end,
                'vault_rpm' => lambda do |kernel_package|
                  install_package("#{kernel_package} from the vault rpm").with(
                    package_name: kernel_package, source: "/opt/parallelcluster/tmp/#{kernel_package}.rpm", ignore_failure: false
                  )
                end,
              }
              kernel_packages.each do |kernel_package|
                steps.each do |step, matcher|
                  if steps.keys.index(step) <= steps.keys.index(source)
                    is_expected.to matcher.call(kernel_package)
                  else
                    is_expected.not_to matcher.call(kernel_package)
                  end
                end

                rpm_path = "/opt/parallelcluster/tmp/#{kernel_package}.rpm"
                if source == 'vault_rpm'
                  is_expected.to create_directory('/opt/parallelcluster/tmp')
                  is_expected.to create_remote_file(rpm_path).with(
                    source: "https://dl.rockylinux.org/vault/rocky/#{version_id}/#{vault_repository}/x86_64/os/Packages/k/#{kernel_package}.rpm"
                  )
                else
                  is_expected.not_to create_remote_file(rpm_path)
                end

                repo_files.each do |repo_file|
                  vault_edit = "Enable the Rocky vault baseurl in #{repo_file} for #{kernel_package}"
                  if source == 'repositories'
                    is_expected.not_to edit_filter_lines(vault_edit)
                  else
                    is_expected.to edit_filter_lines(vault_edit).with(path: repo_file)
                  end
                end
              end
            end
          else
            it 'installs the kernel packages' do
              kernel_packages.each { |kernel_package| is_expected.to install_package(kernel_package) }
            end
          end

          if version.to_i == 9
            it 'writes the marker, pins the releasever and cleans the yum cache, in this order' do
              is_expected.to create_file('/opt/parallelcluster/pin_releasever').with(content: "yes\n")
              is_expected.to create_file('/etc/yum/vars/releasever').with(content: "#{version_id}\n")
              is_expected.to run_execute('yum clean all')
              resources = chef_run.resource_collection.map(&:to_s)
              expect(resources.index('file[/opt/parallelcluster/pin_releasever]')).to be < resources.index('file[/etc/yum/vars/releasever]')
              expect(resources.index('file[/etc/yum/vars/releasever]')).to be < resources.index('execute[yum clean all]')
            end
          else
            it 'does not pin the releasever' do
              is_expected.not_to create_file('/etc/yum/vars/releasever')
            end
          end

          include_examples 'locks the packages'
        end
      end
    end
  end

  [%w(redhat 9), %w(rocky 9)].each do |platform, version|
    context "on #{platform}#{version} when the releasever is already pinned" do
      cached(:chef_run) do
        allow_any_instance_of(Object).to receive(:package_installed?).and_return(true)
        allow(::File).to receive(:exist?).and_call_original
        allow(::File).to receive(:exist?).with('/etc/yum/vars/releasever').and_return(true)
        ConvergeBuildImageKernel.pin(runner(platform: platform, version: version, step_into: ['build_image_kernel']))
      end

      it 'keeps the releasever and does not write the marker' do
        is_expected.not_to create_file('/etc/yum/vars/releasever')
        is_expected.not_to create_file('/opt/parallelcluster/pin_releasever')
        is_expected.not_to run_execute('yum clean all')
      end
    end
  end

  [%w(ubuntu 22.04), %w(ubuntu 24.04)].each do |platform, version|
    { true => 'exists', false => 'does not exist' }.each do |modules_extra_exists, existence|
      context "on #{platform}#{version} when the linux-modules-extra package of the kernel #{existence}" do
        cached(:kernel_release) { '6.8.0-1031-aws' }
        cached(:modules_extra) { "linux-modules-extra-#{kernel_release}" }
        cached(:modules_extra_aws) { %w(linux-modules-extra-aws linux-modules-extra-aws-lts-24.04) }
        cached(:locked_packages) { %w(linux-aws linux-base linux-headers-aws linux-image-aws) + modules_extra_aws }
        cached(:chef_run) do
          stubs_for_provider('build_image_kernel[pin]') do |provider|
            allow(provider).to receive(:apt_package_names).with(modules_extra).and_return(modules_extra_exists ? [modules_extra] : [])
            allow(provider).to receive(:apt_package_names).with('linux-modules-extra-aws').and_return(modules_extra_aws)
          end
          runner = runner(platform: platform, version: version, step_into: ['build_image_kernel']) do |node|
            node.automatic['kernel']['release'] = kernel_release
          end
          ConvergeBuildImageKernel.pin(runner)
        end

        it 'refreshes the package index' do
          is_expected.to update_apt_update('build_image_kernel')
        end

        it 'installs the kernel packages' do
          is_expected.to install_package(["linux-headers-#{kernel_release}"] + (modules_extra_exists ? [modules_extra] : []))
        end

        include_examples 'locks the packages'
      end
    end
  end
end

describe 'build_image_kernel:unpin' do
  releasever_marker = '/opt/parallelcluster/pin_releasever'
  modules_extra_aws = %w(linux-modules-extra-aws linux-modules-extra-aws-lts-24.04)
  {
    %w(amazon 2023) => ['yum versionlock delete', yum_locked_packages('amazon', 'kernel6.12'), '6.12.40-63.114.amzn2023.x86_64'],
    %w(rocky 9) => ['yum versionlock delete', yum_locked_packages('rocky', 'kernel'), '5.14.0-427.13.1.el9_4.x86_64'],
    %w(ubuntu 22.04) => ['apt-mark unhold', %w(linux-aws linux-base linux-headers-aws linux-image-aws) + modules_extra_aws, '6.8.0-1031-aws'],
  }.each do |(platform, version), (unlock_command, locked_packages, kernel_release)|
    [true, false].each do |pinned|
      context "on #{platform}#{version} when the kernel is #{pinned ? '' : 'not '}pinned" do
        cached(:chef_run) do
          allow(::File).to receive(:exist?).and_call_original
          allow(::File).to receive(:exist?).with(KERNEL_MARKER).and_return(pinned)
          allow(::File).to receive(:exist?).with(releasever_marker).and_return(pinned && version == '9')
          stubs_for_provider('build_image_kernel[unpin]') do |provider|
            allow(provider).to receive(:apt_package_names).with('linux-modules-extra-aws').and_return(modules_extra_aws)
          end
          runner = runner(platform: platform, version: version, step_into: %w(build_image_kernel package_lock)) do |node|
            node.automatic['kernel']['release'] = kernel_release
          end
          ConvergeBuildImageKernel.unpin(runner)
        end

        if pinned
          it 'unlocks the packages locked by :pin, then removes the marker' do
            locked_packages.each do |package_name|
              is_expected.to unlock_package_lock(package_name)
              is_expected.to run_execute("#{unlock_command} #{package_name}").with(retries: 3, retry_delay: 5)
            end
            expect(chef_run.find_resources(:package_lock).map(&:name)).to eq(locked_packages)
            is_expected.to delete_file(KERNEL_MARKER)
            resources = chef_run.resource_collection.map(&:to_s)
            expect(resources.index("package_lock[#{locked_packages.last}]")).to be < resources.index("file[#{KERNEL_MARKER}]")
          end
        else
          it 'does nothing' do
            expect(chef_run.find_resources(:package_lock)).to be_empty
            is_expected.not_to delete_file(KERNEL_MARKER)
          end
        end

        if pinned && version == '9'
          it 'removes the releasever, then the marker' do
            is_expected.to delete_file('/etc/yum/vars/releasever')
            is_expected.to delete_file(releasever_marker)
            resources = chef_run.resource_collection.map(&:to_s)
            expect(resources.index('file[/etc/yum/vars/releasever]')).to be < resources.index("file[#{releasever_marker}]")
          end
        else
          it 'keeps the releasever' do
            is_expected.not_to delete_file('/etc/yum/vars/releasever')
            is_expected.not_to delete_file(releasever_marker)
          end
        end
      end
    end
  end
end
