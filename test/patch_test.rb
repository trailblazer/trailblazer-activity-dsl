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
