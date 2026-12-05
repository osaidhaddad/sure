# A zakat payment the user records against a completed hawl. The money
# itself leaves through an ordinary transaction, which already lowers the
# balances the next hawl is measured on; this row only marks the due amount
# as settled.
class ZakatPayment < ApplicationRecord
  belongs_to :user

  validates :amount, numericality: { greater_than: 0 }
  validates :currency, :paid_on, presence: true

  before_validation { self.currency = currency.to_s.upcase.presence }

  scope :reverse_chronological, -> { order(paid_on: :desc, created_at: :desc) }

  def amount_money
    Money.new(amount, currency)
  end
end
