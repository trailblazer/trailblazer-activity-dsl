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
              patch_strategy: Strategy
            )
            .task # we're getting back a Node.
          end

          module Strategy
            def self.call(topology, *adds)
              proc_for_topology =
                if adds[0].is_a?(Array)
                  (id_for_topology, _tw_id), node, _ = adds[0]

                  -> { step Subprocess(node.task), id: id_for_topology, replace: id_for_topology, inherit: true }
                else # in the deepest call this is the actual user Proc.
                  adds[0]
                end

              new_topology = Class.new(topology) do
                instance_exec(&proc_for_topology)
              end
            end

            module Deep
              # NOTE: WIP
              # @experimental
              def self.call(task, *adds)
                if task.is_a?(Class) && task < DSL::Topology # FIXME: any other way to detect that?
                  id, node, action, target = adds[0]

                  if id.is_a?(Array)
                    Strategy.(task, *adds)
                  else
                    Class.new(task) do
                      step node_for_call_task: node, id: id, action => target # DISCUSS: we don't want Subprocess() here, which is what's done in DSL:::Patch.
                    end
                  end
                else
                  Circuit::Adds.(task, *adds)
                end
              end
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
