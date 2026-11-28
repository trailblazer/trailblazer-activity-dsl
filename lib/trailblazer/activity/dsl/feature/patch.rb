module Trailblazer
  class Activity
    module DSL
      module Feature # DISCUSS: this is Topology-specific and should probably reside there?
        # Uses {:inherit} feature.
        module Patch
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

                # segment_activity = task_wrap_circuit_for_segment.to_h[:nodes][:"task_wrap.call_task"].task # FIXME: use Introspect API.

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
