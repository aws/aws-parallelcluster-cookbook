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
default['cluster']['parallelcluster-version'] = '3.16.5'
default['cluster']['parallelcluster-cookbook-version'] = '3.16.5'
default['cluster']['parallelcluster-node-version'] = '3.16.5'

default['cluster']['official_node_package'] = "#{node['cluster']['s3_url']}/parallelcluster/#{node['cluster']['parallelcluster-node-version']}/node/aws-parallelcluster-node-#{node['cluster']['parallelcluster-node-version']}.tgz"

default['cluster']['pypi_dependencies_base_url'] = "#{node['cluster']['artifacts_s3_url']}/dependencies/PyPi/py#{node['cluster']['python-major-minor-version']}"
# Bundle of each virtual environment: <pypi_dependencies_base_url>/<arch>/<version>-<type>.tgz, with its sha256 per arch.
default['cluster']['pypi_dependencies']['cookbook']['version'] = '2026.12.29-5ed20d7d'
default['cluster']['pypi_dependencies']['cookbook']['sha256'] = {
  'x86_64' => 'f0132331d149b74254659c169e1e2e43beab7379e4ef128e7fd7a68440ef700e',
  'aarch64' => 'ab20dabf1bdaa13300e39599e00043631fecd68b0dd6c2d51eb80712ef48dd10',
}
default['cluster']['pypi_dependencies']['node']['version'] = '2026.12.29-9e4e5468'
default['cluster']['pypi_dependencies']['node']['sha256'] = {
  'x86_64' => 'e662cbb6cfd29e182ac556520cf62b20faafabd43ec380cf4a2759728c1fa8cb',
  'aarch64' => 'e662cbb6cfd29e182ac556520cf62b20faafabd43ec380cf4a2759728c1fa8cb',
}
default['cluster']['pypi_dependencies']['cfn']['version'] = '2026.12.29-62060253'
default['cluster']['pypi_dependencies']['cfn']['sha256'] = {
  'x86_64' => 'b5059651d2efe374d4a2bd02386027dbb960ab97462e19d20d46dfe6cef65d25',
  'aarch64' => 'b5059651d2efe374d4a2bd02386027dbb960ab97462e19d20d46dfe6cef65d25',
}
