# frozen_string_literal: true

# Copyright:: 2026 Amazon.com, Inc. and its affiliates. All Rights Reserved.
#
# Licensed under the Apache License, Version 2.0 (the "License"). You may not use this file except in compliance with the
# License. A copy of the License is located at
#
# http://aws.amazon.com/apache2.0/
#
# or in the "LICENSE.txt" file accompanying this file. This file is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES
# OR CONDITIONS OF ANY KIND, express or implied. See the License for the specific language governing permissions and
# limitations under the License.

require_relative '../../../libraries/helpers'

describe 'valid_slurm_nodename?' do
  %w(queue1-st-compute2-1 queue1-dy-compute2-1000 q-st-c-[1-10] my-queue-dy-my-cr-[5]).each do |nodename|
    it "accepts #{nodename}" do
      expect(valid_slurm_nodename?(nodename)).to be true
    end
  end

  ["", "queue1-st-compute2", "Queue1-st-compute2-1", "queue1-st-compute2-1 extra", "queue1-xx-compute2-1",
   "queue1-st-compute2-1\nother", "other\nqueue1-st-compute2-1", "queue1-st-compute2-1;id", nil].each do |nodename|
    it "rejects #{nodename.inspect}" do
      expect(valid_slurm_nodename?(nodename)).to be false
    end
  end
end

describe 'is_static_node?' do
  it 'returns true for a static node' do
    expect(is_static_node?('queue1-st-compute2-1')).to be true
  end

  it 'returns false for a dynamic node' do
    expect(is_static_node?('queue1-dy-compute2-1')).to be false
  end

  it 'raises on a value spanning multiple lines' do
    expect { is_static_node?("x\nqueue1-st-compute2-1") }.to raise_error(/Failed when parsing Compute nodename/)
  end
end
