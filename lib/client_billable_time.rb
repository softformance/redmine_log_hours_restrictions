# Limits users in the "Clients" group to billable time entries, on the server.
#
# Redmine routes nearly every read of time entries through
# TimeEntry.visible_condition: the time entries list and report, their CSV and
# Atom exports, the REST API, the activity page, the spent time shown on issues
# and issue lists, and the project overview. Narrowing that one condition covers
# them all. Version#spent_hours is the exception and is patched separately.
module ClientBillableTime
  CLIENTS_GROUP = 'Clients'
  FIELD_NAME = 'Billable?'
  BILLABLE_VALUE = 'billable'

  def self.restricted?(user)
    user.is_a?(User) && user.groups.to_a.any? { |group| group.lastname == CLIENTS_GROUP }
  end

  def self.field
    TimeEntryCustomField.find_by(:name => FIELD_NAME)
  end

  # Matches entries explicitly marked billable. Entries with no value are left
  # out, exactly as the "Billable time" formula does, so the totals agree.
  # Without the field nothing can be shown to be billable, so nothing matches.
  def self.sql_condition
    billable = field
    return '1=0' if billable.nil?

    "EXISTS (SELECT 1 FROM #{CustomValue.table_name} billable_cv" \
      " WHERE billable_cv.customized_type = 'TimeEntry'" \
      " AND billable_cv.customized_id = #{TimeEntry.table_name}.id" \
      " AND billable_cv.custom_field_id = #{billable.id}" \
      " AND billable_cv.value = #{CustomValue.connection.quote(BILLABLE_VALUE)})"
  end

  def self.billable?(time_entry)
    billable = field
    billable.present? && time_entry.custom_field_value(billable) == BILLABLE_VALUE
  end

  module TimeEntryClassMethods
    def visible_condition(user, options = {})
      condition = super
      return condition unless ClientBillableTime.restricted?(user)

      "(#{condition}) AND #{ClientBillableTime.sql_condition}"
    end
  end

  module TimeEntryMethods
    def visible?(user = nil)
      user ||= User.current
      return false unless super(user)

      !ClientBillableTime.restricted?(user) || ClientBillableTime.billable?(self)
    end
  end

  module VersionMethods
    def spent_hours
      return super unless ClientBillableTime.restricted?(User.current)

      @client_spent_hours ||=
        TimeEntry.visible.joins(:issue).where(:issues => { :fixed_version_id => id }).sum(:hours).to_f
    end
  end
end
