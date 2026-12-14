# frozen_string_literal: true

provides :install_pyenv
unified_mode true

# Resource:: to create a Python virtual environment for a given user

property :python_version, String
property :prefix, String
property :user_only, [true, false], default: false
property :user, String

default_action :run

action :run do
  # Python comes from dependencies.yaml; installing another version needs an override of that entry.
  python_version = dependency_version('python')
  if new_resource.python_version && new_resource.python_version != python_version
    raise "install_pyenv: Python #{new_resource.python_version} is not the dependencies.yaml version #{python_version}"
  end

  if new_resource.user_only
    raise "user property is required for resource install_pyenv when user_only is set to true" unless new_resource.user
    prefix = new_resource.prefix || "#{::File.expand_path("~#{user}")}/.pyenv"
  else
    prefix = new_resource.prefix || node['cluster']['system_pyenv_root']
  end

  directory prefix do
    recursive true
  end

  dependency_download 'python' do
    destination "#{prefix}/Python-#{python_version}.tgz"
  end

  user = new_resource.user || 'root'

  bash "install python #{python_version}" do
    user user
    group 'root'
    cwd "#{prefix}"
    code <<-VENV
    set -e
    tar -xzf Python-#{python_version}.tgz
    cd Python-#{python_version}
    ./configure --prefix=#{prefix}/versions/#{python_version}
    CORES=$(grep processor /proc/cpuinfo | wc -l)
    make -j $CORES
    make install
    VENV
    not_if { Dir.glob("#{prefix}/versions/#{python_version}/bin/python*").any? }
  end
end
