'use client';

import type { PointerEvent, ReactNode } from 'react';
import { useState } from 'react';
import { Icon } from './index';

export function PageHeader({ title, actions }: { title: string; actions?: ReactNode }) {
  return (
    <header className="dashboard-page-header">
      <h1>{title}</h1>
      {actions && <div className="dashboard-header-actions">{actions}</div>}
    </header>
  );
}

export function StatCard({
  label,
  value,
  detail,
  delta,
  tint = 'blue',
  icon = 'grid',
  menuLabel = 'More options',
}: {
  label: string;
  value: ReactNode;
  detail?: ReactNode;
  delta?: ReactNode;
  tint?: 'blue' | 'mint' | 'lilac' | 'cream';
  icon?: string;
  menuLabel?: string;
}) {
  return (
    <article className={`dashboard-stat-card tint-${tint}`}>
      <button type="button" className="dashboard-card-menu" aria-label={menuLabel}><Icon name="dots" /></button>
      <p>{label}</p>
      <strong>{value}</strong>
      {detail && <span className="dashboard-stat-detail">{detail}</span>}
      <div className="dashboard-stat-footer"><span className="dashboard-stat-icon"><Icon name={icon} /></span>{delta && <span className="dashboard-stat-delta">{delta}</span>}</div>
    </article>
  );
}

export function ChartCard({
  title,
  summary,
  detail,
  children,
  series,
  formatValue = (value) => new Intl.NumberFormat().format(value),
  ranges,
  activeRange,
  onRangeChange,
  rangeLabel = 'Chart range',
}: {
  title: string;
  summary?: ReactNode;
  detail?: ReactNode;
  children?: ReactNode;
  series?: readonly { label: string; value: number }[];
  formatValue?: (value: number) => string;
  ranges: readonly string[];
  activeRange: string;
  onRangeChange: (range: string) => void;
  rangeLabel?: string;
}) {
  const [activeIndex, setActiveIndex] = useState(0);
  const values = series ?? [];
  const max = Math.max(1, ...values.map((point) => point.value));
  const min = Math.min(0, ...values.map((point) => point.value));
  const points = values.map((point, index) => ({
    x: values.length < 2 ? 230 : 10 + (index * 440) / (values.length - 1),
    y: 100 - ((point.value - min) / Math.max(1, max - min)) * 76,
  }));
  const line = points.reduce((path, point, index) => {
    if (index === 0) return `M ${point.x} ${point.y}`;
    const previous = points[index - 1];
    const middle = (previous.x + point.x) / 2;
    return `${path} C ${middle} ${previous.y}, ${middle} ${point.y}, ${point.x} ${point.y}`;
  }, '');
  const safeActiveIndex = Math.min(activeIndex, Math.max(0, values.length - 1));
  const point = points[safeActiveIndex];
  function selectNearest(event: PointerEvent<SVGSVGElement>) {
    if (points.length < 2) return;
    const bounds = event.currentTarget.getBoundingClientRect();
    const chartX = ((event.clientX - bounds.left) / bounds.width) * 460;
    let nearestIndex = 0;
    points.forEach((candidate, index) => {
      if (Math.abs(candidate.x - chartX) < Math.abs(points[nearestIndex].x - chartX)) nearestIndex = index;
    });
    setActiveIndex(nearestIndex);
  }
  return (
    <section className="dashboard-chart-card" aria-label={title}>
      <h2>{title}</h2>
      {summary !== undefined && <strong className="dashboard-chart-summary">{summary}</strong>}
      {detail !== undefined && <p className="dashboard-chart-detail">{detail}</p>}
      <div className="dashboard-chart-area">
        {values.length ? (
          <>
            <svg className="dashboard-chart-svg" viewBox="0 0 460 124" role="img" aria-label={title} tabIndex={0} onPointerMove={selectNearest} onFocus={() => setActiveIndex(Math.min(activeIndex, values.length - 1))} onKeyDown={(event) => {
              if (event.key === 'ArrowLeft') setActiveIndex((index) => Math.max(0, index - 1));
              if (event.key === 'ArrowRight') setActiveIndex((index) => Math.min(values.length - 1, index + 1));
            }}>
              <path d={`${line} L 450 120 L 10 120 Z`} className="dashboard-chart-fill" />
              <path d={line} className="dashboard-chart-line" />
              {point && <><line x1={point.x} x2={point.x} y1={point.y} y2="120" className="dashboard-chart-guide" /><circle cx={point.x} cy={point.y} r="6" className="dashboard-chart-point" /></>}
            </svg>
            {point && values[safeActiveIndex] && <output className="dashboard-chart-tooltip" style={{ insetInlineStart: `${(point.x / 460) * 100}%`, insetBlockEnd: `${Math.max(0, (120 - point.y) / 124) * 100}%` }}>{formatValue(values[safeActiveIndex].value)}<span>{values[safeActiveIndex].label}</span></output>}
          </>
        ) : children}
      </div>
      <div className="dashboard-chart-ranges" role="group" aria-label={rangeLabel}>
        {ranges.map((range) => <button key={range} type="button" aria-pressed={range === activeRange} onClick={() => onRangeChange(range)}>{range}</button>)}
      </div>
    </section>
  );
}

export function DataTable({
  columns,
  rows,
  empty,
}: {
  columns: readonly string[];
  rows: readonly (readonly ReactNode[])[];
  empty?: ReactNode;
}) {
  if (!rows.length) return <div className="dashboard-table-empty">{empty ?? <EmptyState />}</div>;
  return (
    <div className="dashboard-table-scroll">
      <table className="dashboard-table">
        <thead><tr>{columns.map((column) => <th key={column} scope="col">{column}</th>)}</tr></thead>
        <tbody>{rows.map((row, index) => <tr key={index}>{row.map((cell, cellIndex) => <td key={cellIndex}>{cell}</td>)}</tr>)}</tbody>
      </table>
    </div>
  );
}

export function FilterPill({
  label,
  value,
  options,
  onChange,
}: {
  label: string;
  value: string;
  options: readonly { value: string; label: string }[];
  onChange: (value: string) => void;
}) {
  return <label className="dashboard-filter-pill"><span>{label}</span><select value={value} onChange={(event) => onChange(event.target.value)}>{options.map((option) => <option key={option.value} value={option.value}>{option.label}</option>)}</select><Icon name="chevron" /></label>;
}

export function PromoCard({
  title,
  emphasis,
  eyebrow,
  body,
  action,
  onAction,
}: {
  title: string;
  emphasis: string;
  eyebrow?: string;
  body: string;
  action: string;
  onAction: () => void;
}) {
  return (
    <aside className="dashboard-promo-stack">
      <div className="dashboard-promo-card">
        {eyebrow && <span className="dashboard-promo-eyebrow">{eyebrow}</span>}
        <h2>{title} <span>{emphasis}</span></h2>
        <p>{body}</p>
        <button type="button" onClick={onAction}>{action}</button>
        <span className="dashboard-promo-line dashboard-promo-line-one" aria-hidden="true" />
        <span className="dashboard-promo-line dashboard-promo-line-two" aria-hidden="true" />
      </div>
    </aside>
  );
}

export function EmptyState({
  title = "You're all caught up",
  body,
  icon = 'check',
  showTitle = true,
}: {
  title?: string;
  body?: string;
  icon?: string;
  showTitle?: boolean;
}) {
  return <div className="dashboard-empty-state"><span><Icon name={icon} /></span>{showTitle && <strong>{title}</strong>}{body && <p>{body}</p>}</div>;
}

export function Skeleton({ className = '' }: { className?: string }) {
  return <div className={`dashboard-skeleton ${className}`} aria-hidden="true" />;
}

export function ErrorState({ title, body, action }: { title: string; body: string; action?: ReactNode }) {
  return <section className="dashboard-state dashboard-error-state" role="alert"><strong>{title}</strong><p>{body}</p>{action}</section>;
}

export function PermissionDenied({ title, body }: { title: string; body: string }) {
  return <section className="dashboard-state dashboard-permission-state" role="status"><Icon name="shield" /><strong>{title}</strong><p>{body}</p></section>;
}

export function ConfirmDialog({
  title,
  description,
  confirmLabel,
  cancelLabel,
  requireReason = false,
  reasonLabel,
  onConfirm,
  onCancel,
}: {
  title: string;
  description: string;
  confirmLabel: string;
  cancelLabel: string;
  requireReason?: boolean;
  reasonLabel?: string;
  onConfirm: (reason?: string) => void;
  onCancel: () => void;
}) {
  return (
    <dialog className="dashboard-confirm-dialog" open aria-labelledby="dashboard-confirm-title">
      <h2 id="dashboard-confirm-title">{title}</h2><p>{description}</p>
      <form onSubmit={(event) => { event.preventDefault(); const data = new FormData(event.currentTarget); onConfirm(requireReason ? String(data.get('reason') ?? '').trim() : undefined); }}>
        {requireReason && <label>{reasonLabel ?? 'Reason'}<textarea name="reason" required /></label>}
        <div><button type="button" onClick={onCancel}>{cancelLabel}</button><button type="submit">{confirmLabel}</button></div>
      </form>
    </dialog>
  );
}
