# frozen_string_literal: true

class CreateJobCounters < ActiveRecord::Migration[7.1]
  def change
    create_table :job_counters do |t|
      t.string :name
      t.integer :count

      t.timestamps
    end
  end
end
