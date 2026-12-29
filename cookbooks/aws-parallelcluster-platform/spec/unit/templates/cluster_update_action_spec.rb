require 'spec_helper'
require 'erb'
require 'open3'
require 'tmpdir'
require 'fileutils'

# Runs the rendered pcluster-check-update.sh and cluster-update-action.sh with fake commands
# to verify how a failure of the update recipes is propagated to the checkpoint handling.
describe 'check_update scripts' do
  let(:templates_dir) { File.expand_path('../../../templates/check_update', __dir__) }

  def render(template, vars, node = {})
    erb = ERB.new(File.read(File.join(templates_dir, template)))
    context = Object.new
    context.instance_variable_set(:@node, node)
    vars.each { |k, v| context.instance_variable_set("@#{k}", v) }
    context.define_singleton_method(:node) { @node }
    erb.result(context.instance_eval { binding })
  end

  def write_exec(path, content)
    File.write(path, "#!/bin/bash\n#{content}\n")
    FileUtils.chmod(0o755, path)
  end

  # Returns [exit_status, output, checkpoint_content]
  def run_update(tmp, cinc_exit_code)
    bin = File.join(tmp, 'bin')
    mon = File.join(tmp, 'mon')
    FileUtils.mkdir_p([bin, mon, "#{tmp}/etc/chef", "#{tmp}/etc/pc", "#{tmp}/opt", "#{tmp}/exec", "#{tmp}/scripts"])
    write_exec("#{bin}/cinc-client", "echo fake cinc-client; exit #{cinc_exit_code}")
    %w(chown chmod sleep).each { |cmd| write_exec("#{bin}/#{cmd}", 'exit 0') }
    write_exec("#{tmp}/opt/fetch_and_run", 'echo fetch_and_run "$@"')
    File.write("#{mon}/LT-dna.json", '{"a":1}')
    File.write("#{mon}/extra.json", '{"b":2}')
    File.write("#{tmp}/etc/pc/pcluster_cookbook_environment.sh", '')
    File.write("#{tmp}/trigger", 'NEW')
    File.write("#{tmp}/checkpoint", 'OLD')

    action = render('cluster-update-action.sh.erb', monitor_shared_dir: mon, launch_template_resource_id: 'LT', exec_tmp_dir: "#{tmp}/exec")
    action = action.gsub('/etc/chef', "#{tmp}/etc/chef").gsub('/etc/parallelcluster', "#{tmp}/etc/pc")
                   .gsub('/opt/parallelcluster/scripts', "#{tmp}/opt").gsub(/^  PATH=.*$/, "  PATH=#{bin}:$PATH;")
                   .gsub(/--logfile \S+/, "--logfile #{tmp}/c.log")
    File.write("#{tmp}/scripts/cluster-update-action.sh", action)
    node = { 'cluster' => { 'scripts_dir' => "#{tmp}/scripts",
                            'update' => { 'trigger_file' => "#{tmp}/trigger", 'checkpoint_file' => "#{tmp}/checkpoint" } } }
    File.write("#{tmp}/scripts/pcluster-check-update.sh", render('pcluster-check-update.sh.erb', {}, node))
    FileUtils.chmod(0o755, Dir["#{tmp}/scripts/*.sh"])

    out, status = Open3.capture2e('bash', "#{tmp}/scripts/pcluster-check-update.sh")
    [status.exitstatus, out, File.read("#{tmp}/checkpoint").strip]
  end

  context 'when cinc-client fails' do
    it 'exits non-zero, skips the post update step and clears the checkpoint so the update is retried' do
      Dir.mktmpdir do |tmp|
        status, out, checkpoint = run_update(tmp, 1)
        expect(status).not_to eq(0)
        expect(out).to include('Update script failed. Clearing checkpoint')
        expect(out).not_to include('fetch_and_run')
        expect(checkpoint).to eq('')
      end
    end
  end

  context 'when cinc-client succeeds' do
    it 'exits 0, runs the post update step and keeps the checkpoint' do
      Dir.mktmpdir do |tmp|
        status, out, checkpoint = run_update(tmp, 0)
        expect(status).to eq(0)
        expect(out).to include('fetch_and_run -postupdate')
        expect(out).to include('Update script completed successfully')
        expect(checkpoint).to eq('NEW')
      end
    end
  end
end
