require "trailblazer/activity"
require "dry/configurable"
# require "forwardable"

module Trailblazer
  class Activity # DISCUSS: the Activity class is defined in the activity gem and already got some {setting} directives.
    module DSL
      def forward_to_builder!(normalizer_name, user_provider = nil, **options, &block) # FIXME: separate module!
        circuit, outputs, _sequence = config.builder.() { send(normalizer_name, user_provider, **options, &block) }

        self.config.circuit, self.config.outputs = circuit, outputs
      end

      module Step
        def step(*args, **options, &block)
          forward_to_builder!(:step, *args, **options, &block)
        end
      end # Step

      module Left
        def left(*args, **options, &block)
          forward_to_builder!(:left, *args, **options, &block)
        end

        alias fail left
      end

      module Pass
        def pass(*args, **options, &block)
          forward_to_builder!(:pass, *args, **options, &block)
        end
      end

      def self.id_for_terminus(semantic:, **)
        :"End.#{semantic}" # TODO: use everywhere
      end

      def self.options_for_terminus_step(semantic:, terminus_class: Terminus::Success)
        {
          task:        terminus = terminus_class.new(semantic: semantic),
          wirings:     wirings_for_terminus(signal: terminus, semantic: semantic),
          id:          DSL.id_for_terminus(semantic: semantic),
          magnetic_to: semantic,
          adds_insertion_args: [:after]
        }
      end

      def self.wirings_for_terminus(signal:, semantic:)
        {
          Output.new(signal, semantic) => DSL::Sequence::Search::Nil.new
        }
      end

      RIGHT_LEFT_OUTPUTS = {
        success: Output.new(Activity::Right, :success),
        failure: Output.new(Activity::Left, :failure),
      }
    end # DSL
  end
end

require "trailblazer/activity/dsl/sequence"
require "trailblazer/activity/dsl/sequence/search"
require "trailblazer/activity/dsl/sequence/compiler"

require "trailblazer/activity/dsl/builder"

require "trailblazer/activity/dsl/topology"
require "trailblazer/activity/dsl/normalizer"
require "trailblazer/activity/dsl/normalizer/step"

require "trailblazer/activity/dsl/feature/output_tuples"
require "trailblazer/activity/dsl/feature/output_tuples/helper"
require "trailblazer/activity/dsl/feature/output_tuples/normalizer"

require "trailblazer/activity/dsl/feature/terminus"
require "trailblazer/activity/dsl/feature/inherit" # DISCUSS: needs to be loaded before Path, currently.
require "trailblazer/activity/dsl/feature/data"

require "trailblazer/activity/path"
require "trailblazer/activity/railway"
require "trailblazer/activity/fast_track"

require "trailblazer/activity/dsl/feature/patch"
require "trailblazer/activity/dsl/feature/subprocess"

require "trailblazer/activity/dsl/feature/path"

require "trailblazer/activity/dsl/feature/extension/task_wrap"
require "trailblazer/activity/dsl/feature/extension/options"

[Trailblazer::Activity::Path, Trailblazer::Activity::Railway, Trailblazer::Activity::FastTrack].each do |topology|
  circuit, outputs, builder, helpers = Trailblazer::Activity::DSL::Topology.build(
    builder: topology.config.builder,

    # DISCUSS: we introduced VariableMapping::TOPOLOGY_BUILD_OPTIONS, should we do that here with all features?
    helpers: {
      Trailblazer::Activity::DSL::Feature::Subprocess::Helper => [:Subprocess], # no :adds.
      Trailblazer::Activity::DSL::Feature::Path::Helper => [:Path], # no :adds.
    },
    adds: [
      # add the {inherit: true} feature:
      [
        :record_options, Trailblazer::Activity::DSL::Feature::Inherit::Normalizer::Node::Record,
        :after, :build_task_wrap_pipeline
      ],
      [
        :replay_options, Trailblazer::Activity::DSL::Feature::Inherit::Normalizer::Node::Replay,
        :after, :build_task_wrap_pipeline
      ],

      # add the {Data.Variable} feature:
      [
        :compile_data, Trailblazer::Activity::DSL::Feature::Data::Normalizer::Node,
        :before, :build_sequence_row
      ],

      # add the :adds_for_task_wrap feature:
      [
        :apply_adds_to_task_wrap_pipeline, Trailblazer::Activity::DSL::Feature::Extension::TaskWrap::Normalizer::Node,
        :before, :build_task_wrap_node
      ]
    ],
    default_options: {
      adds_for_task_wrap: [] # {:adds_for_task_wrap} feature.
    }
  )

  topology.config.builder = builder
  topology.config.options_for_node = {options: {patch_plan: Trailblazer::Activity::DSL::Feature::Patch::Plan.new}} # FIXME: introduce API for this.
  topology.include helpers
end
