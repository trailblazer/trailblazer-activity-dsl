module Trailblazer
  class Activity
    module DSL
      module Feature # DISCUSS: this is Topology-specific and should probably reside there?
        # Uses {:inherit} feature.
        module Patch
          def self.call(topology, path, &block)
            expanded_path = path.collect { |id| [id, :"task_wrap.call_task"] }

            Circuit::Node::Patch.(
              topology.to_node,
              expanded_path,
              adds: block,
              strategy: Strategy.new,
              strategy_for_leaf: Strategy.new(block)
            )
            .task # we're getting back a Node.
          end

          class Strategy < Struct.new(:block)
            REPLACE_STEP_BLOCK = ->(id, node) { step Subprocess(node.task), id: id, replace: id, inherit: true }

            def initialize(block_for_topology = REPLACE_STEP_BLOCK)
              super
            end

            def call(original_topology, node_for_patched_child, hop_to_child)
              id_for_patched_child, _ = hop_to_child

              new_topology = Class.new(original_topology)
              new_topology.instance_exec(id_for_patched_child, node_for_patched_child, &block)
              new_topology
            end
          end

          # module DSL
          #   def patch(*path, &block)
          #     Patch.call(self, path, block, patched_activity: self)
          #   end
          # end
        end # Patch
      end
    end
  end
end
