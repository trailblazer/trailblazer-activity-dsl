require "dry/configurable"

module Trailblazer
  class Activity # DISCUSS: the Activity class is defined in the activity gem and already got some {setting} directives.
    module DSL
      # Class-based DSL to define a circuit (and an activity).
      # NOTE: This is not meant for light-weight library circuits as needed in Reform or Representable,
      #       but for end-user facing business components.
      # NOTE: This used to be named Strategy.
      class Topology
        extend Dry::Configurable

        setting :builder # this keeps the Sequence instance.
        setting :circuit
        setting :outputs
        setting :helpers_module # Contains all macros like Subprocess(, Output() etc.

        setting :options_for_node

        extend DSL # {#forward_to_builder!}
        extend DSL::Step # #step

        def self.to_h # TODO: compute once.
          {
            circuit: config.circuit,
            outputs: config.outputs, # TODO: test me.
            nodes:   config.circuit.nodes, # Introspect API.
          }
        end
# FIXME: test this behavior (Runtime module_.
        # Called per step by Processor: config[] skips dry-configurable's method_missing.
        def self.start_tuple # FIXME: make this nicer, for Processor
          config[:circuit].start_tuple
        end
        def self.resolve(id, signal) # FIXME: make this nicer, for Processor
          config[:circuit].resolve(id, signal)
        end

        module ToNode
          # DISCUSS: not entirely sure this will be the public concept of diving into an Activity.
          # DISCUSS: and not sure if this must be stored somewhere as we don't really need a hardcoded node? not even in OP.
          def to_node
            keyword_options = config.options_for_node
            # options = {}
            # options.merge!(patch_plan: Feature::Patch::Plan.new) # DISCUSS: where to add features?

            Circuit::Node[self, Circuit::Processor, **keyword_options]
          end
        end
        extend ToNode

        def self.inherited(subclass)
          super

          # TODO: extract that to separate method.
          exec_context_for_subclass = subclass.new.freeze

          paths = []
          node_for_subclass = Circuit::Node[subclass.config.circuit, Circuit::Processor] # FIXME: store canonical node somewhere.

          if subclass.config.circuit # FIXME: make check unnecessary.
            paths = Circuit::Node::Introspect.find(node_for_subclass) { |_, node| node.options[:requires_exec_context] }
          end

          paths.each do |path, node|
            *path, id = path

            node_for_subclass = Circuit::Node::Patch.(node_for_subclass, path, adds: [
              [
                id,
                node.merge(merge_to_lib_ctx: {exec_context: exec_context_for_subclass}),
                :replace, id
              ]
            ])
          end

          subclass.config.circuit = node_for_subclass.task

          # when adding new #steps, do it with the new {exec_context}.
          subclass.config.builder = config.builder.clone(defaults: {exec_context: exec_context_for_subclass})
        end

        config.builder = Builder.new(default_options: {})

        def self.build(builder:, default_options:, helpers: false, constants: false, adds:, &block)
          helpers_module = Module.new # FIXME: extract to separate method. # FIXME: test when helpers not given

          if helpers
            helper_modules = helpers.keys
            helper_methods = helpers.values.flatten.uniq # [:Output, :Track, :In, ...]

            helpers_module = Module.new do
              @helper_modules = helper_modules
              @helper_methods = helper_methods
              @constants = constants

              # this is called when doing {MyTopology.include helper}.
              def self.included(includer)
                includer.include *@constants if @constants
                includer.extend *@helper_modules if @helper_modules
                includer.singleton_class.send(:public, *@helper_methods)
              end
            end
          end

          builder = builder.clone(
            defaults: default_options,
            # default_options: default_options,
            adds: adds,
            helpers: helper_modules
          )

          circuit, outputs, _ = builder.(&block) if block_given?

          return circuit, outputs, builder, helpers_module
        end
      end
    end # DSL
  end
end

