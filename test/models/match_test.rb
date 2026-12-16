# frozen_string_literal: true

require 'test_helper'

class MatchTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  test 'a double bye can finish without a winner and queues normal finalization jobs once' do
    match = matches(:tournament_1_bout_1000)
    match.update_columns(w1: nil, w2: nil, winner_id: nil, finished: nil, win_type: nil, score: nil,
                         finalized_at: nil, mat_id: nil, loser1_name: 'BYE', loser2_name: 'BYE')

    assert_predicate match, :double_bye?
    assert_enqueued_with(job: AdvanceWrestlerJob, args: [[match.id], match.tournament_id]) do
      assert_enqueued_with(job: FillBoutBoardJob, args: [match.tournament_id]) do
        match.update!(finished: 1, win_type: 'BYE', score: '')
      end
    end

    assert_predicate match.reload, :valid?
    assert_nil match.winner_id
    assert_not_nil match.finished_at
    assert_not_nil match.finalized_at
    assert_no_enqueued_jobs { assert_not match.finalize_once? }
  end

  test 'a bye with a wrestler still requires a winner' do
    match = matches(:tournament_1_bout_1000)
    match.assign_attributes(w2: nil, winner_id: nil, finished: 1, win_type: 'BYE', score: '',
                            loser1_name: nil, loser2_name: 'BYE')

    assert_not_predicate match, :double_bye?
    assert_not_predicate match, :valid?
    assert_includes match.errors[:winner_id], 'cannot be blank'
  end

  test 'empty double bye slots do not permit a decision without a winner' do
    match = matches(:tournament_1_bout_1000)
    match.assign_attributes(w1: nil, w2: nil, winner_id: nil, finished: 1, win_type: 'Decision', score: '2-0',
                            loser1_name: 'BYE', loser2_name: 'BYE')

    assert_not_predicate match, :valid?
    assert_includes match.errors[:winner_id], 'cannot be blank'
  end

  test 'point results require winner-first whole scores and the correct margin' do
    match = matches(:tournament_1_bout_1000)
    match.assign_attributes(finished: 1, winner_id: match.w2)

    {
      'Decision' => [%w[1-0 9-2], ['0-0', '1-2', '10-2', '-1-0', '1.5-0', '4-1 extra', "5-1\n", '5-', nil]],
      'Major' => [%w[10-2 16-2], %w[9-2 17-2]],
      'Tech Fall' => [%w[17-2 102-2], %w[16-2]]
    }.each do |win_type, (valid_scores, invalid_scores)|
      match.win_type = win_type
      valid_scores.each do |score|
        match.score = score
        assert match.valid?, "Expected #{win_type} with #{score.inspect} to be valid"
      end
      invalid_scores.each do |score|
        match.score = score
        assert_not match.valid?, "Expected #{win_type} with #{score.inspect} to be invalid"
        assert match.errors[:score].present?
      end
    end
  end

  test 'pin results require a complete elapsed time with valid seconds' do
    match = matches(:tournament_1_bout_1000)
    match.assign_attributes(finished: 1, winner_id: match.w1, win_type: 'Pin')

    %w[0:00 2:03 02:03 10:59].each do |score|
      match.score = score
      assert match.valid?, "Expected pin with #{score.inspect} to be valid"
    end
    [nil, '', '2:60', '2:3', '2:03extra', "2:03\n", '-1:05'].each do |score|
      match.score = score
      assert_not match.valid?, "Expected pin with #{score.inspect} to be invalid"
      assert match.errors[:score].present?
    end
  end

  test 'switching to a no-score result clears an omitted score and rejects a supplied score' do
    match = matches(:tournament_1_bout_1000)
    match.update_columns(finished: 1, finalized_at: Time.current, winner_id: match.w1, win_type: 'Decision', score: '3-1')

    assert_not match.update(win_type: 'Forfeit', score: '3-1')
    assert_equal 'Decision', match.reload.win_type
    assert match.update(win_type: 'Forfeit')
    assert_equal '', match.reload.score
  end

  test 'finalizing locks tournament mats before the match' do
    match = matches(:tournament_1_bout_1000)
    match.update_columns(finished: 1, winner_id: match.w1, finalized_at: nil, mat_id: nil)
    match.define_singleton_method(:enqueue_post_finalize_jobs!) { true }
    queries = []
    subscriber = ActiveSupport::Notifications.subscribe('sql.active_record') do |*, payload|
      queries << payload[:sql] if payload[:sql].start_with?('SELECT')
    end

    assert match.finalize_once?

    mat_query = queries.index { |sql| sql.include?("FROM #{Mat.quoted_table_name}") }
    match_query = queries.index { |sql| sql.include?("FROM #{Match.quoted_table_name}") }
    assert_not_nil mat_query
    assert_not_nil match_query
    assert_operator mat_query, :<, match_query
    assert_not_nil match.reload.finalized_at
  ensure
    ActiveSupport::Notifications.unsubscribe(subscriber) if subscriber
  end

  test 'finished score correction does not finalize twice' do
    match = matches(:tournament_1_bout_1000)
    match.update_columns(mat_id: nil, finalized_at: nil)
    enqueued_jobs = 0
    match.define_singleton_method(:enqueue_post_finalize_jobs!) do
      enqueued_jobs += 1
      true
    end

    match.update!(winner_id: match.w1, win_type: 'Decision', score: '3-1', finished: 1)

    assert_equal 1, enqueued_jobs
    assert_not_nil match.reload.finalized_at

    match.update!(score: '4-1')

    assert_equal 1, enqueued_jobs
  end

  test 'finalizing queue1 promotes queue2 to queue1 before background jobs run' do
    previous_queue_adapter = ActiveJob::Base.queue_adapter
    ActiveJob::Base.queue_adapter = :test
    mat = mats(:one)
    queue1_match = matches(:tournament_1_bout_1000)
    queue2_match = matches(:tournament_1_bout_1001)
    mat.update!(queue1: queue1_match.id, queue2: queue2_match.id, queue3: nil, queue4: nil)
    queue1_match.update_columns(mat_id: mat.id, finalized_at: nil, finished: nil, winner_id: nil, win_type: nil, score: nil)
    queue2_match.update_columns(mat_id: mat.id)

    assert_enqueued_with(job: AdvanceWrestlerJob, args: [[queue1_match.id], queue1_match.tournament_id]) do
      assert_enqueued_with(job: FillBoutBoardJob, args: [queue1_match.tournament_id]) do
        queue1_match.update!(winner_id: queue1_match.w1, win_type: 'Decision', score: '3-1', finished: 1)
      end
    end

    assert_equal queue2_match.id, mat.reload.queue1
    assert_nil mat.queue2
    assert_nil queue1_match.reload.mat_id
  ensure
    ActiveJob::Base.queue_adapter.enqueued_jobs.clear if ActiveJob::Base.queue_adapter.respond_to?(:enqueued_jobs)
    ActiveJob::Base.queue_adapter = previous_queue_adapter
  end

  test 'finalizing queue2 leaves queue1 unchanged before background jobs run' do
    previous_queue_adapter = ActiveJob::Base.queue_adapter
    ActiveJob::Base.queue_adapter = :test
    mat = mats(:one)
    queue1_match = matches(:tournament_1_bout_1000)
    queue2_match = matches(:tournament_1_bout_1001)
    mat.update!(queue1: queue1_match.id, queue2: queue2_match.id, queue3: nil, queue4: nil)
    queue1_match.update_columns(mat_id: mat.id)
    queue2_match.update_columns(mat_id: mat.id, finalized_at: nil, finished: nil, winner_id: nil, win_type: nil, score: nil)

    assert_enqueued_with(job: AdvanceWrestlerJob, args: [[queue2_match.id], queue2_match.tournament_id]) do
      assert_enqueued_with(job: FillBoutBoardJob, args: [queue2_match.tournament_id]) do
        queue2_match.update!(winner_id: queue2_match.w1, win_type: 'Decision', score: '3-1', finished: 1)
      end
    end

    mat.reload
    assert_equal queue1_match.id, mat.queue1
    assert_equal queue2_match.id, mat.queue2
  ensure
    ActiveJob::Base.queue_adapter.enqueued_jobs.clear if ActiveJob::Base.queue_adapter.respond_to?(:enqueued_jobs)
    ActiveJob::Base.queue_adapter = previous_queue_adapter
  end

  test 'Match should not be valid if win type is a pin and a score is provided' do
    create_double_elim_tournament_single_weight(14, 'Regular Double Elimination 1-8')
    matches = @tournament.matches.reload
    matches.select { |m| m.round == 1 }
    match = matches.first
    match.winner_id = match.w1
    match.finished = 1
    match.win_type = 'Pin'
    match.score = '0-0'
    match.save
    assert_not match.valid?
  end
  test 'Match should not be valid if win type is a pin and an incorrect time is provided' do
    create_double_elim_tournament_single_weight(14, 'Regular Double Elimination 1-8')
    matches = @tournament.matches.reload
    matches.select { |m| m.round == 1 }
    match = matches.first
    match.winner_id = match.w1
    match.finished = 1
    match.win_type = 'Pin'
    match.score = ':03'
    match.save
    assert_not match.valid?
  end
  test 'Match should be valid if win type is a pin and a correct time is provided' do
    create_double_elim_tournament_single_weight(14, 'Regular Double Elimination 1-8')
    matches = @tournament.matches.reload
    matches.select { |m| m.round == 1 }
    match = matches.first
    match.winner_id = match.w1
    match.finished = 1
    match.win_type = 'Pin'
    match.score = '0:03'
    match.save
    assert match.valid?
  end
  test 'Match should be valid if win type is a pin and a correct time is provided with an extra 0' do
    create_double_elim_tournament_single_weight(14, 'Regular Double Elimination 1-8')
    matches = @tournament.matches.reload
    matches.select { |m| m.round == 1 }
    match = matches.first
    match.winner_id = match.w1
    match.finished = 1
    match.win_type = 'Pin'
    match.score = '00:03'
    match.save
    assert match.valid?
  end
  test 'Match should be valid if win type is a decision and a correct score is provided' do
    create_double_elim_tournament_single_weight(14, 'Regular Double Elimination 1-8')
    matches = @tournament.matches.reload
    matches.select { |m| m.round == 1 }
    match = matches.first
    match.winner_id = match.w1
    match.finished = 1
    match.win_type = 'Decision'
    match.score = '1-0'
    match.save
    assert match.valid?
  end
  test 'Match should not be valid if win type is a decision and a time is provided' do
    create_double_elim_tournament_single_weight(14, 'Regular Double Elimination 1-8')
    matches = @tournament.matches.reload
    matches.select { |m| m.round == 1 }
    match = matches.first
    match.winner_id = match.w1
    match.finished = 1
    match.win_type = 'Decision'
    match.score = '1:00'
    match.save
    assert_not match.valid?
  end
  test 'Match should not be valid if win type is a bye and a score is provided' do
    create_double_elim_tournament_single_weight(14, 'Regular Double Elimination 1-8')
    matches = @tournament.matches.reload
    matches.select { |m| m.round == 1 }
    match = matches.first
    match.winner_id = match.w1
    match.finished = 1
    match.win_type = 'BYE'
    match.score = '1:00'
    match.save
    assert_not match.valid?
  end
  test 'Match should be valid if win type is a bye and a score is not provided' do
    create_double_elim_tournament_single_weight(14, 'Regular Double Elimination 1-8')
    matches = @tournament.matches.reload
    matches.select { |m| m.round == 1 }
    match = matches.first
    match.winner_id = match.w1
    match.finished = 1
    match.win_type = 'BYE'
    match.score = ''
    match.save
    assert match.valid?
  end
  test 'Match should not be valid if an incorrect win type is given' do
    create_double_elim_tournament_single_weight(14, 'Regular Double Elimination 1-8')
    matches = @tournament.matches.reload
    matches.select { |m| m.round == 1 }
    match = matches.first
    match.winner_id = match.w1
    match.finished = 1
    match.win_type = 'TEST'
    match.save
    assert_not match.valid?
  end
  test 'Match should not be valid when the winner is not in the match' do
    create_double_elim_tournament_single_weight(14, 'Regular Double Elimination 1-8')
    match = @tournament.matches.reload.first
    outsider = match.weight.wrestlers.find { |wrestler| [match.w1, match.w2].exclude?(wrestler.id) }
    match.winner_id = outsider.id
    match.finished = 1
    match.win_type = 'Decision'
    match.score = '1-0'

    assert_not match.valid?
    assert_includes match.errors[:winner_id], 'must be one of the wrestlers in the match'
  end
  test 'Match should not be valid if an incorrect bracket position is given' do
    create_double_elim_tournament_single_weight(14, 'Regular Double Elimination 1-8')
    matches = @tournament.matches.reload
    matches.select { |m| m.round == 1 }
    match = matches.first
    match.bracket_position = 'TEST'
    match.save
    assert_not match.valid?
  end
  test 'Match should not be valid if an incorrect overtime_type is given' do
    create_double_elim_tournament_single_weight(14, 'Regular Double Elimination 1-8')
    matches = @tournament.matches.reload
    matches.select { |m| m.round == 1 }
    match = matches.first
    match.overtime_type = 'TEST'
    match.save
    assert_not match.valid?
  end

  test 'Match pin_time_in_seconds should properly handle format mm:ss' do
    create_double_elim_tournament_single_weight(14, 'Regular Double Elimination 1-8')
    matches = @tournament.matches.reload
    match = matches.first
    match.winner_id = match.w1
    match.finished = 1
    match.win_type = 'Pin'
    match.score = '02:03'
    match.save
    assert_equal 123, match.reload.pin_time_in_seconds
  end

  test 'Match pin_time_in_seconds should properly handle format m:ss' do
    create_double_elim_tournament_single_weight(14, 'Regular Double Elimination 1-8')
    matches = @tournament.matches.reload
    match = matches.first
    match.winner_id = match.w1
    match.finished = 1
    match.win_type = 'Pin'
    match.score = '2:03'
    match.save
    assert_equal 123, match.reload.pin_time_in_seconds
  end

  test 'Match gets a finished_at value when finished changes and is 1' do
    create_double_elim_tournament_single_weight(14, 'Regular Double Elimination 1-8')
    matches = @tournament.matches.reload
    match = matches.first
    match.winner_id = match.w1
    match.finished = 1
    match.win_type = 'Pin'
    match.score = '2:03'
    match.save
    # Assert finished_at is not nil
    assert_not_nil match.reload.finished_at, 'finished_at should not be nil when finished is set to 1'
  end

  test 'Match gets a finished_at value when finished changes and is 1 and finished_at does not change when winner id is changed' do
    create_double_elim_tournament_single_weight(14, 'Regular Double Elimination 1-8')
    matches = @tournament.matches.reload
    match = matches.first
    match.winner_id = match.w1
    match.finished = 1
    match.win_type = 'Pin'
    match.score = '2:03'
    match.save

    finished_at = match.reload.finished_at

    # Assert finished_at is not nil
    assert_not_nil finished_at, 'finished_at should not be nil when finished is set to 1'

    match.winner_id = match.w2
    match.save

    # Assert finished_at did not change
    assert_equal match.reload.finished_at, finished_at
  end
end
