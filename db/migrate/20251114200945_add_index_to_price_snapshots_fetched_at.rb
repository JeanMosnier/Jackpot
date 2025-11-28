# frozen_string_literal: true

class AddIndexToPriceSnapshotsFetchedAt < ActiveRecord::Migration[7.1]
  def change
    add_index :price_snapshots, %i[cryptocurrency_id fetched_at]
  end
end
