import { ExternalCalendarEvent } from '../data/ExternalCalendarModels';
import { AgentExternalEvent } from './AgentToolModels';

/**
 * Project a cached read-only external event into the Agent's external-event shape.
 * The `external::` id prefix is the cross-platform read-only marker: write tools reject it,
 * and task lookups route it to the external snapshot instead of the task table.
 */
export function agentExternalEventFrom(event: ExternalCalendarEvent): AgentExternalEvent {
  const item = new AgentExternalEvent(
    `external::${event.id}`,
    event.title.length > 0 ? event.title : '未命名日程',
    event.startDate,
    event.endDate
  );
  item.description = event.description;
  item.location = event.location;
  item.startTime = event.startTime;
  item.endTime = event.endTime;
  item.allDay = event.allDay;
  item.timezone = event.timezone;
  item.status = event.status;
  item.sourceName = event.sourceName;
  item.calendarName = event.calendarName;
  item.calendarColor = event.calendarColor;
  item.recurring = event.recurring;
  item.url = event.url;
  return item;
}
