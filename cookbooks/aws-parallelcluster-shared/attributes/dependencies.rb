# Third-party dependencies (versions, files, checksums) from files/dependencies.yaml, one entry per
# dependency under node['cluster'][<name>] (next to the dependency's other attributes, e.g. slurm.install_dir).
# Override an entry with DevSettings ExtraChefAttributes: {"cluster": {"<name>": {"version": ..., "files": [...]}}}
ParallelClusterDependencies.load.each do |name, entry|
  entry.each { |key, value| default['cluster'][name][key] = value }
end
