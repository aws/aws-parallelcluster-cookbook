# Python Version
default['cluster']['python-version'] = '3.14.11'
default['cluster']['python-major-minor-version'] = '3.14'

# Test mode: install Python and dependencies from internet instead of pre-built S3 packages
# Set to true when testing new Python versions before artifacts are available in S3
default['cluster']['install_python_from_internet'] = false

# Opt-out: install the aws-parallelcluster-node package from PyPI instead of the
# official S3 bucket.
default['cluster']['install_node_from_internet'] = false

# ParallelCluster versions
default['cluster']['parallelcluster-version'] = '3.16.4'
default['cluster']['parallelcluster-cookbook-version'] = '3.16.4'
default['cluster']['parallelcluster-node-version'] = '3.16.4'

default['cluster']['official_node_package'] = "#{node['cluster']['s3_url']}/parallelcluster/#{node['cluster']['parallelcluster-node-version']}/node/aws-parallelcluster-node-#{node['cluster']['parallelcluster-node-version']}.tgz"

default['cluster']['pypi_dependencies_base_url'] = "#{node['cluster']['artifacts_s3_url']}/dependencies/PyPi/py#{node['cluster']['python-major-minor-version']}"
# Bundle of each virtual environment: <pypi_dependencies_base_url>/<arch>/<version>-<type>.tgz, with its sha256 per arch.
default['cluster']['pypi_dependencies']['cookbook']['version'] = '2026.12.09-a4a58663'
default['cluster']['pypi_dependencies']['cookbook']['sha256'] = {
  'x86_64' => '7e6046536242898b4957b0e41456bc306fc8f073b1eeec828c528086004caccf',
  'aarch64' => '4c75e599fd269e95e4fa68f1fd374f91c447d0635d3e642b95c198891790e312',
}
default['cluster']['pypi_dependencies']['node']['version'] = '2026.12.09-e304d90b'
default['cluster']['pypi_dependencies']['node']['sha256'] = {
  'x86_64' => '73976f217c7b05747fc1a52570d3da7fa4003ebc87304b9ad4ea2e2fe95d6b7f',
  'aarch64' => '73976f217c7b05747fc1a52570d3da7fa4003ebc87304b9ad4ea2e2fe95d6b7f',
}
default['cluster']['pypi_dependencies']['cfn']['version'] = '2026.12.09-af549e1f'
default['cluster']['pypi_dependencies']['cfn']['sha256'] = {
  'x86_64' => '59d1b951bd7fb088a6438c1786aa0ba26d5e9cb3e8ca12eed81d0929b008d47e',
  'aarch64' => '59d1b951bd7fb088a6438c1786aa0ba26d5e9cb3e8ca12eed81d0929b008d47e',
}
