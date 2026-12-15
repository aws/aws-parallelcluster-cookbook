require 'spec_helper'

class ConvergeGrubCmdline
  def self.append(chef_run, arguments)
    chef_run.converge_dsl('aws-parallelcluster-platform') do
      grub_cmdline 'test' do
        arguments arguments
      end
    end
  end
end

describe 'grub_cmdline:append' do
  for_all_oses do |platform, version|
    context "on #{platform}#{version}" do
      cached(:arguments) { %w(rd.driver.blacklist=nouveau nouveau.modeset=0) }
      cached(:chef_run) do
        ConvergeGrubCmdline.append(runner(platform: platform, version: version, step_into: ['grub_cmdline']), arguments)
      end

      it 'appends the arguments to GRUB_CMDLINE_LINUX' do
        is_expected.to append_grub_cmdline('test')
        arguments.each do |argument|
          is_expected.to edit_add_to_list("Add #{argument} to GRUB_CMDLINE_LINUX").with(
            path: '/etc/default/grub',
            pattern: 'GRUB_CMDLINE_LINUX="',
            delim: [' '],
            ends_with: '"',
            entry: argument,
            ignore_missing: false
          )
        end
      end

      it 'regenerates the grub configuration' do
        is_expected.to run_execute('Regenerate grub configuration for test').with_command(
          platform == 'ubuntu' ? 'update-grub' : 'grub2-mkconfig -o /boot/grub2/grub.cfg'
        )
      end
    end
  end
end
