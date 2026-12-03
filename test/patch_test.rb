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

  it "Circuit::Node::Patch using a [Activity, Activity] path and patching on the Topology level" do
    my_block = ->(*) { step T.def_steps(:d).method(:d), before: :c, id: :d }

    my_top_node = Trailblazer::Circuit::Node[my_activity, Trailblazer::Circuit::Processor]

    my_patched_activity = Trailblazer::Circuit::Node::Patch.(
      my_top_node,
      [[:after_a, :"task_wrap.call_task"], [:after_b, :"task_wrap.call_task"]], # path.
      adds: my_block,
      patch_strategy: Trailblazer::Activity::DSL::Feature::Patch::Strategy,
    )

    assert_run my_activity, seq: [:a, :b, :c], terminus: :success
    assert_run my_patched_activity.task, seq: [:a, :b, :d, :c], terminus: :success
  end

  it "Patch::Strategy::Deep: we can dive into nested topologies and patch circuits, eg of task_wrap, too" do
    my_distinguishing_adds_processor = Trailblazer::Activity::DSL::Feature::Patch::Strategy::Deep

    my_top_node = Trailblazer::Circuit::Node[my_activity, Trailblazer::Circuit::Processor]

    # my_patched_activity = Trailblazer::Circuit::Node::Patch.(my_top_node, [:after_a, :"task_wrap.call_task", :after_b, :"task_wrap.call_task"], block: my_block, adds: nil)
    my_patched_activity = Trailblazer::Circuit::Node::Patch.(
      my_top_node,

      [[:after_a, :"task_wrap.call_task"], [:after_b, :"task_wrap.call_task"], :c, :"task_wrap.call_task"],
      adds: [[:bla, Trailblazer::Circuit::Node[T.def_task(:x), Trailblazer::Circuit::Task::Adapter::LibInterface], :before, :invoke_provider]],

      patch_strategy: my_distinguishing_adds_processor
    )

    assert_run my_activity, seq: [:a, :b, :c], terminus: :success
    assert_run my_patched_activity.task, seq: [:a, :b, :x, :c], terminus: :success
  end

  it "DSL::Feature::Patch.call automatically expands the path, implementing the behavior we had in 2.1" do
    my_block = ->(*) { step T.def_steps(:d).method(:d), before: :c, id: :d }

    my_top_node = Trailblazer::Circuit::Node[my_activity, Trailblazer::Circuit::Processor]

    my_patched_activity = Trailblazer::Activity::DSL::Feature::Patch.(
      my_top_node,
      [
        :after_a, # we add :"task_wrap.call_task"
        :after_b  # we add :"task_wrap.call_task"
      ], &my_block
    )

    my_patched_activity = my_patched_activity.task # FIXME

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

    my_controller = Class.new(Trailblazer::Activity::Railway) do
      step :c
      step Subprocess(controller
        # , patch: { [:advance] => -> { step T.def_steps(:h).method(:h), id: :h } }
        ),
        id: :controller,
        Output(:g_failure) => Terminus(:g_failure)

      include T.def_steps(:c)
    end

    my_top_node = Trailblazer::Circuit::Node[my_controller, Trailblazer::Circuit::Processor]

    my_patched_activity = Trailblazer::Activity::DSL::Feature::Patch.(
      my_top_node,
      [
        :controller,
        :advance
      ],
      &-> { step T.def_steps(:h).method(:h), id: :h }
    )

    my_patched_activity = my_patched_activity.task # FIXME

    assert_run controller, terminus: :g_failure, seq: [:g], target_ctx: {seq: [], g: false}
    assert_run my_patched_activity, terminus: :success, seq: [:c, :g, :f, :h, :d], target_ctx: {seq: []}
    assert_run my_patched_activity, terminus: :g_failure, seq: [:c, :g], target_ctx: {seq: [], g: false}
  end
end
