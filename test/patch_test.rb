require "test_helper"

class PatchTest < Minitest::Spec
  let(:my_activity) do
    my_nested_nested = Class.new(Trailblazer::Activity::Path) do
      step :c
      include T.def_steps(:c)
    end

    my_nested = Class.new(Trailblazer::Activity::Path) do
      step :b
      step Subprocess(my_nested_nested), id: :after_b
      include T.def_steps(:b)
    end

    my_activity = Class.new(Trailblazer::Activity::Path) do
      step :a
      step Subprocess(my_nested), id: :after_a
      include T.def_steps(:a)
    end
  end

  it "{Circuit::Node::Patch.call} accepts our {:patch_strategy} and allows patching Topologys, only. that's why the path contains hops" do
    my_block = ->(*) { step T.def_steps(:d).method(:d), before: :c, id: :d }

    my_patched_activity = Trailblazer::Circuit::Node::Patch.(
      my_activity.to_node,
      [
        [:after_a, :"task_wrap.call_task"], [:after_b, :"task_wrap.call_task"]], # path.
      adds: nil,
      strategy: Trailblazer::Activity::DSL::Feature::Patch::Strategy.new,
      strategy_for_leaf: Trailblazer::Activity::DSL::Feature::Patch::Strategy.new(my_block)
    )

    assert_run my_activity, seq: [:a, :b, :c], terminus: :success
    assert_run my_patched_activity.task, seq: [:a, :b, :d, :c], terminus: :success
  end

  it "the {path} can be set up Option instances where we can configure each patch step individually" do
    patch = Trailblazer::Circuit::Node::Patch

    # my_patched_activity = Trailblazer::Circuit::Node::Patch.(my_top_node, [:after_a, :"task_wrap.call_task", :after_b, :"task_wrap.call_task"], block: my_block, adds: nil)
    adds = [[:bla, Trailblazer::Circuit::Node[T.def_task(:x), Trailblazer::Circuit::Task::Adapter::LibInterface], :before, :invoke_provider]]

    my_strategy_to_replace_the_call_task = Trailblazer::Activity::DSL::Feature::Patch::Strategy.new(
      ->(id, node) { step node_for_call_task: node, id: id, replace: id, inherit: true }
    )

    my_patched_activity = Trailblazer::Circuit::Node::Patch.(
      my_activity.to_node,

      [
        patch::Option[[:after_a, :"task_wrap.call_task"], Trailblazer::Activity::DSL::Feature::Patch::Strategy.new],
        patch::Option[[:after_b, :"task_wrap.call_task"], Trailblazer::Activity::DSL::Feature::Patch::Strategy.new],
        patch::Option[[:c, :"task_wrap.call_task"], my_strategy_to_replace_the_call_task],
      ],
      strategy_for_leaf: patch::Strategy::Leaf[adds], # Here, we want low-level ADDS as we're altering the {Step} pipe.
      adds: nil
    )

    assert_run my_activity, seq: [:a, :b, :c], terminus: :success
    assert_run my_patched_activity.task, seq: [:a, :b, :x, :c], terminus: :success
  end

  it "{DSL::Feature::Patch.call} automatically expands the path, implementing the behavior we had in 2.1" do
    my_block = ->(*) { step T.def_steps(:d).method(:d), before: :c, id: :d }

    my_patched_activity = Trailblazer::Activity::DSL::Feature::Patch.(
      my_activity, # we can pass in the Topology, not a Node instance!
      [
        :after_a, # we add :"task_wrap.call_task"
        :after_b  # we add :"task_wrap.call_task"
      ], &my_block
    )

    assert_run my_activity, seq: [:a, :b, :c], terminus: :success
    assert_run my_patched_activity, seq: [:a, :b, :d, :c], terminus: :success
  end

  it "two consecutive Patch.(), one level" do
    my_activity = self.my_activity

    my_patched_activity = Trailblazer::Activity::DSL::Feature::Patch.(
      my_activity, # we can pass in the Topology, not a Node instance!
      [:after_a]
    ) { step T.def_steps(:d).method(:d), before: :b, id: :d }

    my_patched_activity_2 = Trailblazer::Activity::DSL::Feature::Patch.(
      my_patched_activity, # we can pass in the Topology, not a Node instance!
      [:after_a]
    ) { step T.def_steps(:f).method(:f), before: :b, id: :f }

    assert_run my_activity, seq: [:a, :b, :c], terminus: :success
    assert_run my_patched_activity,   seq: [:a, :d, :b, :c], terminus: :success
    assert_run my_patched_activity_2, seq: [:a, :d, :f, :b, :c], terminus: :success
  end

  it "two consecutive Patch.(), both two level" do
    my_activity = self.my_activity

    my_patched_activity = Trailblazer::Activity::DSL::Feature::Patch.(
      my_activity, # we can pass in the Topology, not a Node instance!
      [:after_a, :after_b]
    ) { step T.def_steps(:d).method(:d), before: :c, id: :d }

    my_patched_activity_2 = Trailblazer::Activity::DSL::Feature::Patch.(
      my_patched_activity, # we can pass in the Topology, not a Node instance!
      [:after_a, :after_b]
    ) { step T.def_steps(:f).method(:f), before: :c, id: :f }

    assert_run my_activity, seq: [:a, :b, :c], terminus: :success
    assert_run my_patched_activity,   seq: [:a, :b, :d, :c], terminus: :success
    assert_run my_patched_activity_2, seq: [:a, :b, :d, :f, :c], terminus: :success
  end

  it "two consecutive Patch.(), first two level, then one level" do
    my_activity = self.my_activity

    my_patched_activity = Trailblazer::Activity::DSL::Feature::Patch.(
      my_activity, # we can pass in the Topology, not a Node instance!
      [:after_a, :after_b]
    ) { step T.def_steps(:d).method(:d), before: :c, id: :d }

    my_patched_activity_2 = Trailblazer::Activity::DSL::Feature::Patch.(
      my_patched_activity, # we can pass in the Topology, not a Node instance!
      [:after_a]
    ) {
      step T.def_steps(:e).method(:e), after: :b, id: :e
      # Trailblazer::Developer.puts(self)
    }

    assert_run my_activity, seq: [:a, :b, :c], terminus: :success
    assert_run my_patched_activity,   seq: [:a, :b, :d, :c], terminus: :success
    assert_run my_patched_activity_2, seq: [:a, :b, :e, :d, :c], terminus: :success
  end

  # ┌─#<Class:0x000078a83448aa08>────────────────────────────────────────────────────────────────┐
  # │       Wrap/WrapUnitTest::HandleUnsafeProcess ▶ End.success ▶ End.failure                   │
  # │                      task_wrap.call_task ──┘                                               │
  # │                        block_activity ─┤                                                   │
  # │                                 b ─┤   │     ▶ End.success ▶ End.failure                   │
  # │          task_wrap.call_task ──┘   │   │                                                   │
  # │                         b ─┤       │   │     ▶ End.success ▶ End.failure

  let(:my_patch_plan_for_wrap) {
    ->(hop) {
      return [Trailblazer::Circuit::Node::Patch::Option[:block_activity, Trailblazer::Circuit::Node::Patch::Strategy]],
        [:block_activity],
        Array(hop) # FIXME: always make it array.
    }
  }

  it "DSL:::Patch compiles hops by querying topologys (or whatever has an options[:patch_plan]) on the way" do
    my_block_activity = Class.new(Trailblazer::Activity::Path) do
      step :b
      include T.def_steps(:b)
    end

    my_wrap_node = Trailblazer::Circuit.Builder(
      [:block_activity, my_block_activity, Trailblazer::Circuit::Processor],
      [:translate_signal, T.def_task(:translate_signal)],
      options: {patch_plan: my_patch_plan_for_wrap}
    )

    my_activity = Class.new(Trailblazer::Activity::Path) do
      step :a
      step node_for_call_task: my_wrap_node, id: :Wrap
      include T.def_steps(:a)
    end

    patched_topology = Trailblazer::Activity::DSL::Feature::Patch.(
      my_activity,
      [:Wrap], # => Wrap, task_wrap.call_task, block_activity
    ) do |*|
      step T.def_steps(:pre_check).method(:pre_check), before: :b
    end

    assert_run my_activity, seq: [:a, :b, :translate_signal], terminus: :success
    assert_run patched_topology, seq: [:a, :pre_check, :b, :translate_signal], terminus: :success
  end

  it "two levels nesting of Wrap() is patchable" do
    my_block_activity = Class.new(Trailblazer::Activity::Path) do
      step :b
      include T.def_steps(:b)
    end

    my_wrap_node = Trailblazer::Circuit.Builder(
      [:block_activity, my_block_activity, Trailblazer::Circuit::Processor],
      [:translate_signal, T.def_task(:translate_signal)],
      options: {patch_plan: my_patch_plan_for_wrap}
    )

    my_block_activity = Class.new(Trailblazer::Activity::Path) do
      step :c
      include T.def_steps(:c)
      step node_for_call_task: my_wrap_node, id: :inner_wrap # this is roughly {step Wrap()}.
    end

    my_wrap_node = Trailblazer::Circuit.Builder(
      [:block_activity, node: my_block_activity.to_node],
      [:translate_signal, T.def_task(:translate_signal)],
      options: {patch_plan: my_patch_plan_for_wrap}
    )

    my_activity = Class.new(Trailblazer::Activity::Path) do
      step :a
      step node_for_call_task: my_wrap_node, id: :Wrap
      include T.def_steps(:a)
    end

    patched_topology = Trailblazer::Activity::DSL::Feature::Patch.(
      my_activity,
      [:Wrap, :inner_wrap], # => Wrap, task_wrap.call_task, block_activity
    ) do |*|
      step T.def_steps(:pre_check).method(:pre_check), before: :b
    end

    assert_run my_activity, seq: [:a, :c, :b, :translate_signal, :translate_signal], terminus: :success
    assert_run patched_topology, seq: [:a, :c, :pre_check, :b, :translate_signal, :translate_signal], terminus: :success
  end

  it "mixing nodes with and without options[:patch_plan]" do
    my_block_activity = Class.new(Trailblazer::Activity::Path) do
      step :c
      include T.def_steps(:c)
    end

    my_wrap_node = Trailblazer::Circuit.Builder(
      [:block_activity, my_block_activity, Trailblazer::Circuit::Processor], # another topology.
      [:translate_signal, T.def_task(:translate_signal)]
      # NOTE: we're *not* providing a :patch_plan here.
    )

    my_activity = Class.new(Trailblazer::Activity::Path) do
      step node_for_call_task: my_wrap_node, id: :MyWrap
    end

    patched_topology = Trailblazer::Activity::DSL::Feature::Patch.(
      my_activity,
      [
        :MyWrap,
        [:block_activity], # FIXME: always translate to Array(hop).
        # :block_activity,
      ],
    ) do |*|
      step T.def_steps(:b).method(:b), before: :c
    end

    assert_run patched_topology, seq: [:b, :c, :translate_signal], terminus: :success
  end

  it "retains wirings in patched activity" do
    advance = Class.new(Trailblazer::Activity::Railway) do
      step :g,
        Output(:failure) => Terminus(:g_failure)
      step :f

      include T.def_steps(:g, :f)
    end

    controller = Class.new(Trailblazer::Activity::Railway) do
      step Subprocess(advance),
        id: :advance,
        Output(:g_failure) => Terminus(:g_failure)
      step :d

      include T.def_steps(:d)
    end

    my_controller_topology = Class.new(Trailblazer::Activity::Railway) do
      step :c
      step Subprocess(controller
        # , patch: { [:advance] => -> { step T.def_steps(:h).method(:h), id: :h } }
        ),
        id: :controller,
        Output(:g_failure) => Terminus(:g_failure)

      include T.def_steps(:c)
    end

    my_patched_activity = Trailblazer::Activity::DSL::Feature::Patch.(
      my_controller_topology,
      [
        :controller,
        :advance
      ],
      &->(*) { step T.def_steps(:h).method(:h), id: :h }
    )

    assert_run controller, terminus: :g_failure, seq: [:g], target_ctx: {seq: [], g: false}
    assert_run my_patched_activity, terminus: :success, seq: [:c, :g, :f, :h, :d], target_ctx: {seq: []}
    assert_run my_patched_activity, terminus: :g_failure, seq: [:c, :g], target_ctx: {seq: [], g: false}
  end
end
