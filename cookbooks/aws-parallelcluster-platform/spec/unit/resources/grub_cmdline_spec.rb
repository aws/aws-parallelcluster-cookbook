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
    [true, false].each do |line_present|
      context "on #{platform}#{version} when GRUB_CMDLINE_LINUX is #{line_present ? '' : 'not '}set" do
        cached(:arguments) { %w(rd.driver.blacklist=nouveau nouveau.modeset=0) }
        cached(:chef_run) do
          allow(File).to receive(:exist?).and_call_original
          allow(File).to receive(:exist?).with('/etc/default/grub').and_return(true)
          stubs_for_provider('grub_cmdline[test]') do |provider|
            allow(provider).to receive(:grub_variable_set?).with('/etc/default/grub', 'GRUB_CMDLINE_LINUX').and_return(line_present)
          end
          ConvergeGrubCmdline.append(runner(platform: platform, version: version, step_into: ['grub_cmdline']), arguments)
        end

        it "#{line_present ? 'does not add' : 'adds'} the GRUB_CMDLINE_LINUX line" do
          if line_present
            is_expected.not_to edit_append_if_no_line('Add GRUB_CMDLINE_LINUX')
          else
            is_expected.to edit_append_if_no_line('Add GRUB_CMDLINE_LINUX').with(path: '/etc/default/grub', line: 'GRUB_CMDLINE_LINUX=""')
          end
        end

        it 'appends the arguments to the uncommented GRUB_CMDLINE_LINUX' do
          is_expected.to append_grub_cmdline('test')
          arguments.each do |argument|
            is_expected.to edit_add_to_list("Add #{argument} to GRUB_CMDLINE_LINUX").with(
              path: '/etc/default/grub',
              pattern: '^GRUB_CMDLINE_LINUX="',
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

        # grub2-mkconfig does not update the BLS entries on RHEL/Rocky 9
        el9 = %w(redhat rocky).include?(platform) && version.to_i == 9
        it "#{el9 ? 'adds' : 'does not add'} the arguments to the boot entries with grubby" do
          grubby = "Add the arguments to the boot entries for test"
          if el9
            is_expected.to run_execute(grubby).with_command("grubby --update-kernel=ALL --args=\"#{arguments.join(' ')}\"")
          else
            is_expected.not_to run_execute(grubby)
          end
        end
      end
    end
  end
end
