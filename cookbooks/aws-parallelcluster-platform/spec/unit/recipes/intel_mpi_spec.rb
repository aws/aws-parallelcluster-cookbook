require 'spec_helper'

describe 'aws-parallelcluster-platform::intel_mpi' do
  cached(:source_dir) { 'source_dir_for_tests' }
  cached(:aws_region) { 'region_for_tests' }
  cached(:intelmpi_version) { '2021.19' }
  cached(:intelmpi_full_version) { '2021.19.2.17' }
  cached(:chef_run) do
    runner = ChefSpec::Runner.new do |node|
      node.override['cluster']['sources_dir'] = source_dir
      node.override['cluster']['region'] = aws_region
      node.override['cluster']['intel_mpi'] = {
        'version' => intelmpi_full_version,
        'files' => [{ 'arch' => 'x86_64', 'vendor_url' => "https://registrationcenter-download.intel.com/akdlm/IRC_NAS/uuid/intel-mpi-#{intelmpi_full_version}_offline.sh",
                      'pcluster_s3_path' => "impi/intel-mpi-#{intelmpi_full_version}_offline.sh", 'sha256' => 'abc' }],
      }
    end
    runner.converge(described_recipe)
  end

  it 'sets up intel mpi' do
    is_expected.to write_node_attributes('dump node attributes')
  end

  it 'shares the major.minor version with InSpec tests' do
    expect(chef_run.node['cluster']['intelmpi']['major_minor_version']).to eq(intelmpi_version)
  end

  it 'installs modules' do
    is_expected.to setup_modules('Prerequisite: Environment modules')
  end

  it 'fetches intel mpi installer script' do
    is_expected.to download_dependency_download('intel_mpi').with(
      destination: "#{source_dir}/intel-mpi-#{intelmpi_full_version}_offline.sh",
      mode: '0744'
    )
  end

  it 'installs intel mpi' do
    is_expected.to run_bash('install intel mpi').with(
      cwd: source_dir,
      creates: "/opt/intel/mpi/#{intelmpi_version}"
    ).with_code(/chmod \+x intel-mpi-#{intelmpi_full_version}_offline.sh/)
                                                .with_code(%r{--remove-extracted-files yes -a --silent --eula accept --install-dir /opt/intel})
                                                .with_code(/rm -f intel-mpi-#{intelmpi_full_version}_offline.sh/)
  end

  it 'appends intel module file dir to modules config' do
    is_expected.to append_to_config_modules('append intel modules file dir to modules conf')
      .with_line("/opt/intel/mpi/#{intelmpi_version}/etc/modulefiles/")
  end

  it 'renames intel mpi module' do
    is_expected.to run_execute('rename intel mpi modules file name').with(
      command: "mv /opt/intel/mpi/#{intelmpi_version}/etc/modulefiles/mpi /opt/intel/mpi/#{intelmpi_version}/etc/modulefiles/intelmpi",
      creates: "/opt/intel/mpi/#{intelmpi_version}/etc/modulefiles/intelmpi"
    )
  end

  it 'adds Qt source file' do
    is_expected.to create_template("/opt/intel/mpi/#{intelmpi_version}/qt_source_code.txt").with(
      source: 'intel_mpi/qt_source_code.erb',
      owner: 'root',
      group: 'root',
      mode: '0644',
      variables: {
        aws_region: aws_region,
        aws_domain: 'test_aws_domain',
        intelmpi_qt_version: '6.5.3',
      }
    )
  end
end
