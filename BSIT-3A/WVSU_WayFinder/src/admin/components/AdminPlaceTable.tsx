import { useEffect, useState } from "react";
import type { AdminPlace } from "../AdminData";
import { kindLabels, statusLabels } from "../AdminData";
import { sanitizeHttpsUrl } from "../../lib/url";
import { bundledPhotoForDbId } from "../../wf/core";
import AdminIcon from "./AdminIcon";
import AdminPagination from "./AdminPagination";

const TABLE_PAGE_SIZE = 25;

export function StatusBadge({ status }: { status: AdminPlace["status"] }) {
  return <span className={`admin-status admin-status-${status}`}>{statusLabels[status]}</span>;
}

export default function AdminPlaceTable({
  places,
  onEdit,
  onDelete,
  selectedIds,
  onToggleSelect,
  onToggleSelectAll,
  allPlaces = places,
}: {
  places: AdminPlace[];
  onEdit: (place: AdminPlace) => void;
  onDelete?: (place: AdminPlace) => void;
  selectedIds?: Set<string>;
  onToggleSelect?: (id: string) => void;
  onToggleSelectAll?: (ids: string[]) => void;
  allPlaces?: AdminPlace[];
}) {
  const [page, setPage] = useState(1);
  const totalPages = Math.max(1, Math.ceil(places.length / TABLE_PAGE_SIZE));
  const currentPage = Math.min(page, totalPages);

  useEffect(() => {
    setPage((current) => (current > totalPages ? totalPages : current));
  }, [totalPages]);

  if (places.length === 0) {
    return (
      <div className="admin-empty">
        <span className="admin-empty-icon"><AdminIcon name="directory" size={24} /></span>
        <strong>No matching records</strong>
        <p>Try changing your search or filters, or add a new location.</p>
      </div>
    );
  }

  const visiblePlaces = places.slice((currentPage - 1) * TABLE_PAGE_SIZE, currentPage * TABLE_PAGE_SIZE);
  const selectable = Boolean(selectedIds && onToggleSelect && onToggleSelectAll);
  const allVisibleSelected = selectable && visiblePlaces.length > 0 && visiblePlaces.every((place) => selectedIds?.has(place.id));

  return (
    <>
      <div className="admin-table-wrap">
        <table className="admin-table admin-place-table">
          <thead>
            <tr>
              {selectable && (
                <th className="admin-table-select-col">
                  <input
                    type="checkbox"
                    aria-label="Select all visible locations"
                    checked={allVisibleSelected}
                    onChange={() => onToggleSelectAll?.(visiblePlaces.map((place) => place.id))}
                  />
                </th>
              )}
              <th>Name</th>
              <th>Type</th>
              <th>Where</th>
              <th>Status</th>
              <th>Updated</th>
              <th><span className="admin-visually-hidden">Actions</span></th>
            </tr>
          </thead>
          <tbody>
            {visiblePlaces.map((place) => {
              const safePhoto = sanitizeHttpsUrl(place.photoUrl) ?? (place.kind === "building" ? bundledPhotoForDbId(place.id)?.src : undefined);
              return (
                <tr key={place.id}>
                  {selectable && (
                    <td className="admin-table-select-col">
                      <input
                        type="checkbox"
                        aria-label="Select location"
                        aria-describedby={`place-name-${place.id}`}
                        checked={selectedIds?.has(place.id) ?? false}
                        onChange={() => onToggleSelect?.(place.id)}
                      />
                    </td>
                  )}
                  <td>
                    <div className="admin-record-name">
                      <span className="admin-record-icon">
                        {safePhoto
                          ? <img className="admin-record-thumb" src={safePhoto} alt="" />
                          : <AdminIcon name={place.kind === "building" ? "building" : place.kind === "room" ? "rooms" : place.kind === "office" ? "office" : place.kind === "college" ? "college" : "building"} size={19} />}
                      </span>
                      <span>
                        <strong id={`place-name-${place.id}`}>{place.name}</strong>
                        <small title={place.roomCode || place.shortName || place.id}>{place.roomCode || place.shortName || place.id}</small>
                      </span>
                    </div>
                  </td>
                  <td>{kindLabels[place.kind]}</td>
                  <td>{place.parentId ? (allPlaces.find((item) => item.id === place.parentId)?.name ?? "Building not found") : "—"}</td>
                  <td><StatusBadge status={place.status} /></td>
                  <td>{place.updatedAt}</td>
                  <td>
                    <div className="admin-table-actions">
                      <button type="button" className="admin-text-action" onClick={() => onEdit(place)}>
                        <AdminIcon name="edit" size={16} /> Edit
                      </button>
                      {onDelete && (
                        <button
                          type="button"
                          className="admin-text-action admin-text-action-danger"
                          onClick={() => onDelete(place)}
                          aria-label={`Delete ${place.name}`}
                        >
                          Delete
                        </button>
                      )}
                    </div>
                  </td>
                </tr>
              );
            })}
          </tbody>
        </table>
      </div>
      <AdminPagination page={currentPage} pageSize={TABLE_PAGE_SIZE} totalItems={places.length} onPageChange={setPage} />
    </>
  );
}
