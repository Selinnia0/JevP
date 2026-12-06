# frozen_string_literal: true

require_relative "test_helper"

class CatalogTest < Minitest::Test
  C = Yenilik::Catalog

  def test_every_problem_has_exactly_four_contradictions
    assert_equal C::PROBLEMS.keys.sort, C::MATRIX.keys.sort
    C::MATRIX.each do |problem, row|
      assert_equal 4, row.size, "#{problem} için 4 çelişki olmalı"
      row.each_key { |c| assert C::CONTRADICTIONS.key?(c), "#{c} çelişki kataloğunda yok" }
    end
  end

  def test_every_cell_has_four_known_unique_solutions
    C::MATRIX.each do |problem, row|
      row.each do |contradiction, solutions|
        assert_equal 4, solutions.size, "#{problem} × #{contradiction}"
        assert_equal solutions, solutions.uniq
        solutions.each { |s| assert C::SOLUTIONS.key?(s), "#{s} çözüm kataloğunda yok" }
      end
    end
  end

  def test_none_is_appended_last_to_every_list
    lists = [C.problem_options] +
            C::MATRIX.flat_map do |problem, row|
              [C.contradiction_options(problem)] + row.keys.map { |c| C.solution_options(problem, c) }
            end
    lists.each do |options|
      assert_equal :none, options.keys.last
      assert_equal 1, options.keys.count(:none)
    end
    assert_equal 6, C.problem_options.size
    assert_equal 5, C.contradiction_options(:performance).size
    assert_equal 5, C.solution_options(:performance, :resource_cost).size
  end

  def test_contradiction_options_follow_matrix_order
    assert_equal %i[resource_cost consistency complexity dependency none],
                 C.contradiction_options(:performance).keys
  end

  def test_keys_are_symbols_and_tables_frozen
    all_keys = C::MATRIX.keys + C::MATRIX.values.flat_map(&:keys) + C::MATRIX.values.flat_map(&:values).flatten
    assert all_keys.all?(Symbol)
    [C::PROBLEMS, C::CONTRADICTIONS, C::SOLUTIONS, C::MATRIX, *C::MATRIX.values].each { |t| assert_predicate t, :frozen? }
  end

  def test_unknown_problem_raises
    assert_raises(KeyError) { C.contradiction_options(:unknown) }
  end
end
