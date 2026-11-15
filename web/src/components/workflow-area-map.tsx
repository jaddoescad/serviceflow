"use client";

import { useEffect, useRef } from "react";
import "leaflet/dist/leaflet.css";

export type Outline = [number, number][];

/** A place tried against the outline: a green or red pin with its address. */
export type TriedPlace = { lat: number; lng: number; label: string; inside: boolean };

const handle = (size: number, fill: string, stroke: string) =>
  `<div style="width:${size}px;height:${size}px;border-radius:999px;background:${fill};border:2px solid ${stroke};box-shadow:0 1px 3px rgba(0,0,0,.3);cursor:grab"></div>`;

/**
 * The service area on a map. While `drawing`, a click adds a point to the
 * outline. Points can be dragged; dragging the small dot between two points
 * adds one there; double-clicking a point removes it. With no outline, the
 * radius around the centre is shown dashed.
 */
export function AreaMap({
  center,
  radiusKm,
  outline,
  drawing,
  tried,
  onChange,
}: {
  center: { lat: number; lng: number };
  radiusKm: number;
  outline: Outline;
  drawing: boolean;
  tried: TriedPlace | null;
  onChange: (outline: Outline) => void;
}) {
  const container = useRef<HTMLDivElement>(null);
  const map = useRef<import("leaflet").Map | null>(null);
  const leaflet = useRef<typeof import("leaflet") | null>(null);
  const layers = useRef<import("leaflet").LayerGroup | null>(null);
  const fitted = useRef(false);
  // The click handler is set up once; it reads the latest of these.
  const latest = useRef({ outline, drawing, onChange });
  latest.current = { outline, drawing, onChange };

  useEffect(() => {
    let disposed = false;
    (async () => {
      const L = await import("leaflet");
      if (disposed || !container.current) return;
      leaflet.current = L;
      const created = L.map(container.current, { center: [center.lat, center.lng], zoom: 9, scrollWheelZoom: false, doubleClickZoom: false });
      L.tileLayer("https://tile.openstreetmap.org/{z}/{x}/{y}.png", {
        attribution: '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a>',
        maxZoom: 19,
      }).addTo(created);
      created.on("click", (event) => {
        const { outline: points, drawing: adding, onChange: change } = latest.current;
        if (adding) change([...points, [round(event.latlng.lat), round(event.latlng.lng)]]);
      });
      layers.current = L.layerGroup().addTo(created);
      map.current = created;
      draw();
    })();
    return () => {
      disposed = true;
      map.current?.remove();
      map.current = null;
    };
    // Set up once; draw() below keeps it current.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  useEffect(() => {
    draw();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [outline, drawing, tried, radiusKm, center.lat, center.lng]);

  function draw() {
    const L = leaflet.current;
    const group = layers.current;
    const shown = map.current;
    if (!L || !group || !shown) return;
    group.clearLayers();
    shown.getContainer().style.cursor = drawing ? "crosshair" : "";
    const brand = getComputedStyle(document.documentElement).getPropertyValue("--color-brand").trim() || "#2563eb";

    if (!outline.length) {
      const circle = L.circle([center.lat, center.lng], {
        radius: radiusKm * 1000,
        color: brand,
        weight: 2,
        dashArray: "6 6",
        fillOpacity: 0.06,
        interactive: false,
      }).addTo(group);
      if (!fitted.current) {
        shown.fitBounds(circle.getBounds(), { padding: [10, 10] });
        fitted.current = true;
      }
    } else {
      const shape =
        outline.length >= 3 && !drawing
          ? L.polygon(outline, { color: brand, weight: 2, fillOpacity: 0.1, interactive: false })
          : L.polyline(outline.length >= 3 ? [...outline, outline[0]] : outline, { color: brand, weight: 2, dashArray: drawing ? "6 6" : undefined, interactive: false });
      shape.addTo(group);
      if (!fitted.current && outline.length >= 3) {
        shown.fitBounds(L.latLngBounds(outline), { padding: [20, 20] });
        fitted.current = true;
      }
      const moved = [...outline];
      const update = () => shape.setLatLngs(shape instanceof L.Polygon || moved.length < 3 ? moved : [...moved, moved[0]]);

      outline.forEach((point, index) => {
        const vertex = L.marker(point, {
          draggable: true,
          icon: L.divIcon({ className: "", iconSize: [14, 14], iconAnchor: [7, 7], html: handle(14, "#fff", brand) }),
          title: "Drag to move, double-click to remove",
        }).addTo(group);
        vertex.on("drag", (event) => {
          const { lat, lng } = (event.target as import("leaflet").Marker).getLatLng();
          moved[index] = [lat, lng];
          update();
        });
        vertex.on("dragend", () => onChange(moved.map(([lat, lng]) => [round(lat), round(lng)])));
        vertex.on("dblclick", (event) => {
          L.DomEvent.stop(event);
          if (outline.length > 3 || drawing) onChange(outline.filter((_, at) => at !== index));
        });
      });

      // Between each two points, a dot to drag out into a new point.
      if (outline.length >= 3 && !drawing) {
        outline.forEach((point, index) => {
          const next = outline[(index + 1) % outline.length];
          const middle: [number, number] = [(point[0] + next[0]) / 2, (point[1] + next[1]) / 2];
          const dot = L.marker(middle, {
            draggable: true,
            opacity: 0.75,
            icon: L.divIcon({ className: "", iconSize: [10, 10], iconAnchor: [5, 5], html: handle(10, brand, "#fff") }),
            title: "Drag to add a point",
          }).addTo(group);
          dot.on("dragend", (event) => {
            const { lat, lng } = (event.target as import("leaflet").Marker).getLatLng();
            onChange([...outline.slice(0, index + 1), [round(lat), round(lng)], ...outline.slice(index + 1)]);
          });
        });
      }
    }

    if (tried) {
      L.circleMarker([tried.lat, tried.lng], {
        radius: 7,
        color: "#fff",
        weight: 2,
        fillColor: tried.inside ? "#16a34a" : "#dc2626",
        fillOpacity: 1,
      })
        // As text: the label is an address Google returned.
        .bindTooltip(Object.assign(document.createElement("span"), { textContent: tried.label }), {
          permanent: true,
          direction: "top",
          offset: [0, -8],
        })
        .addTo(group);
    }
  }

  return <div ref={container} className="h-96 overflow-hidden rounded-[var(--radius)] border border-[var(--color-border)]" />;
}

const round = (value: number) => Math.round(value * 100_000) / 100_000;
