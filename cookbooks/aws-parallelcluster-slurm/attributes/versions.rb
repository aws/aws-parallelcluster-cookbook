# Slurm: the version comes from dependencies.yaml. Set commit or branch to build a development
# snapshot from base_url/<commit or branch>.tar.gz instead.
default['cluster']['slurm']['commit'] = ''
default['cluster']['slurm']['branch'] = ''
default['cluster']['slurm']['base_url'] = 'https://github.com/SchedMD/slurm/archive'
