module Trailblazer
  class Activity
    module DSL
      module Feature # DISCUSS: this is Topology-specific and should probably reside there?
        # Uses {:inherit} feature.
        module Patch
          class Plan
            def call(hop)
              return [] if hop == [] # DISCUSS: this is the "final" query to eg Wrap.

              plan = [
                Circuit::Node::Patch::Option[hop, Strategy.new(Strategy::PATCH_TOPOLOGY_CIRCUIT)],
                Circuit::Node::Patch::Option[:"task_wrap.call_task", Circuit::Node::Patch::Strategy],
              ]

              return plan, [hop, :"task_wrap.call_task"]
            end
          end

          def self.call(topology, path, &block)
            node_for_topology = topology.to_node

            patch_plan = compute_patch_plan(node_for_topology, path)
            # pp patch_plan
# TODO: the leaf+strategy is added in Circuit:::Patch, how could we improve that?

            Circuit::Node::Patch.(
              node_for_topology,
              patch_plan,
              adds: block,
              strategy: Strategy.new,
              strategy_for_leaf: Strategy.new(block)
            )
            .task # we're getting back a Node.
          end


          # [
          #   patch::Option[[:"Wrap/WrapUnitTest::HandleUnsafeProcess"], MY_STRATEGY_TO_PATCH_THE_TOPOLOGY_CIRCUIT], # replace the entire tw pipe node.
          #   patch::Option[:"task_wrap.call_task", patch::Strategy], # replace pipe from Wrap in tw using Circuit:::Patch.
          #   patch::Option[:block_activity, patch::Strategy], # replace block activity in pipe using Circuit:::Patch.
          # ]
          def self.compute_patch_plan(node, user_path)
            path = [*user_path, []]

            path.flat_map do |hop|
              if patch_plan = node.options[:patch_plan]
                plan, hop = patch_plan.(hop)
              else
                # raise hop.inspect
                plan = hop
              end
              # puts "@@@@@ #{hop.inspect}"

              node = Circuit::Node::Introspect.find_path(node, hop) if hop  # TODO: {find_path} could return same node when hop==nil?

              plan
            end
            .compact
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

            def self.update_sequence_row(ctx, *args, sequence:, id:, node:, **options)
              sequence_row = sequence.nodes[id]

              sequence_row = Sequence::Row.new(sequence_row.to_h.merge(node: node))

              return ctx.merge(sequence_row: sequence_row, adds_insertion_args: [:replace, id]), *args
            end

            NORMALIZER = Circuit::Builder.Circuit(
              [:bla___FIXME, method(:update_sequence_row)],
              # [:build_sequence_row, Normalizer.method(:build_sequence_row)],
              [:compile_adds_for_sequence, Normalizer.method(:compile_adds_for_sequence)],
            )

            # DISCUSS: we might rearrange how things like macros get patched by allowing the patch to re-run the macro.
            PATCH_TOPOLOGY_CIRCUIT = ->(id, node) do
              step node: node, id: id, replace: id, normalizer: NORMALIZER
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
