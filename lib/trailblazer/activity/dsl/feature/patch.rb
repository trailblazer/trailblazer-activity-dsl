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
            REPLACE_STEP = ->(id, node) { step Subprocess(node.task), id: id, replace: id, inherit: true }

            def initialize(block_for_topology = REPLACE_STEP)
              super
            end

            def call(original_topology, node_for_patched_child, hop_to_child)
              id_for_patched_child, _ = hop_to_child

              new_topology = Class.new(original_topology)
              new_topology.instance_exec(id_for_patched_child, node_for_patched_child, &block)
              new_topology
            end

            # NOTE: why we need this? see note [12.12.].
            # DISCUSS: we might rearrange how things like macros get patched by allowing the patch to re-run the macro.
            PATCH_TOPOLOGY_CIRCUIT = ->(id, node) do # TODO: test me.
              # The problem is, we cannot use
              #   step node_for_call_task: node, id: id, replace: id, inherit: true
              # because it will reset the :outputs, so we really brute-force the new circuit into the Topology.
              config.circuit = Trailblazer::Circuit::Adds.(
                config.circuit,
                [id, node, :replace, id]
              )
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
