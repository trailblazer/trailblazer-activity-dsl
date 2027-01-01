module Trailblazer
  class Activity
    module DSL
      # FIXME: we should move the Step logic here, it's much more intuitive.
      #
      # Normalizer, in DSL, in short, produces a :wirings and :node, which is then enveloped
      # by a Sequence::Row, and ultimately inserted into the sequence via :adds_for_sequence.
      class Normalizer
        def self.call(normalizer, **options)
          lib_ctx, _ = Circuit::Processor.(normalizer, options, Circuit::Node::Runner.new, nil) # DISCUSS: use Node logic here?

          return lib_ctx[:adds_for_sequence]
        end
      end
    end
  end
end
