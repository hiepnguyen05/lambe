import { Injectable, Logger, Optional } from '@nestjs/common';
import { RedisCacheService } from '../../../../infrastructure/cache/redis-cache.service';

export interface TrackingRoute {
  coordinates: [number, number][];
  distanceMeters: number;
  durationSeconds: number;
  source?: 'geoapify';
}

const QUOTE_DISTANCE_TIMEOUT_MS = 800;
const QUOTE_DISTANCE_TTL_SECONDS = 300;
const ROUTE_CACHE_TTL_SECONDS = 120;

type RoutePoint = { latitude: number; longitude: number };

function isFinitePoint(point: RoutePoint): boolean {
  return Number.isFinite(point.latitude) && Number.isFinite(point.longitude);
}

function drivingRouteUrl(
  baseUrl: string,
  origin: RoutePoint,
  destination: RoutePoint,
  query: string,
): string {
  const coordinates = `${origin.longitude},${origin.latitude};${destination.longitude},${destination.latitude}`;
  return `${baseUrl.replace(/\/$/, '')}/route/v1/driving/${coordinates}?${query}`;
}

function geoapifyRouteUrl(
  apiKey: string,
  origin: RoutePoint,
  destination: RoutePoint,
): string {
  const query = new URLSearchParams({
    waypoints: `${origin.latitude},${origin.longitude}|${destination.latitude},${destination.longitude}`,
    mode: 'drive',
    units: 'metric',
    format: 'geojson',
    apiKey,
  });
  return `https://api.geoapify.com/v1/routing?${query.toString()}`;
}

@Injectable()
export class OsrmRoutingService {
  private readonly logger = new Logger(OsrmRoutingService.name);

  constructor(@Optional() private readonly cache?: RedisCacheService) {}

  async getDistanceMeters(
    origin: RoutePoint,
    destination: RoutePoint,
  ): Promise<number | null> {
    if (!isFinitePoint(origin) || !isFinitePoint(destination)) return null;
    if (
      origin.latitude === destination.latitude &&
      origin.longitude === destination.longitude
    ) {
      return 0;
    }
    const baseUrl = process.env.OSRM_URL;
    if (!baseUrl) return null;
    const cacheKey = `lambe:osrm:distance:v1:${origin.latitude.toFixed(3)},${origin.longitude.toFixed(3)}:${destination.latitude.toFixed(3)},${destination.longitude.toFixed(3)}`;
    const cached = await this.cache?.get<number>(cacheKey);
    if (typeof cached === 'number' && Number.isFinite(cached)) {
      return cached;
    }
    const url = drivingRouteUrl(
      baseUrl,
      origin,
      destination,
      'overview=false&steps=false',
    );
    try {
      const response = await fetch(url, {
        redirect: 'error',
        signal: AbortSignal.timeout(QUOTE_DISTANCE_TIMEOUT_MS),
      });
      if (!response.ok) return null;
      const payload: unknown = await response.json();
      if (!isDistanceResponse(payload)) return null;
      const distance = payload.routes[0].distance;
      void this.cache?.set(cacheKey, distance, QUOTE_DISTANCE_TTL_SECONDS);
      return distance;
    } catch (error: unknown) {
      this.logger.warn(
        `OSRM distance unavailable: ${error instanceof Error ? error.message : 'unknown error'}`,
      );
      return null;
    }
  }

  async getRoute(
    origin: RoutePoint,
    destination: RoutePoint,
  ): Promise<TrackingRoute | null> {
    if (!isFinitePoint(origin) || !isFinitePoint(destination)) return null;
    const geoapifyApiKey = process.env.GEOAPIFY_API_KEY?.trim();
    const baseUrl = process.env.OSRM_URL ?? '';
    if (!geoapifyApiKey && !baseUrl) return null;
    const provider = geoapifyApiKey ? 'geoapify' : 'osrm';
    const cacheKey = `lambe:${provider}:route:v1:${origin.latitude.toFixed(4)},${origin.longitude.toFixed(4)}:${destination.latitude.toFixed(4)},${destination.longitude.toFixed(4)}`;
    const cached = await this.cache?.get<TrackingRoute>(cacheKey);
    if (
      cached &&
      Array.isArray(cached.coordinates) &&
      cached.coordinates.length >= 2 &&
      typeof cached.distanceMeters === 'number' &&
      typeof cached.durationSeconds === 'number'
    ) {
      return cached;
    }
    const url = geoapifyApiKey
      ? geoapifyRouteUrl(geoapifyApiKey, origin, destination)
      : drivingRouteUrl(
          baseUrl,
          origin,
          destination,
          'overview=full&geometries=geojson&steps=false',
        );
    try {
      const response = await fetch(url, {
        redirect: 'error',
        signal: AbortSignal.timeout(2500),
      });
      if (!response.ok) {
        if (geoapifyApiKey) {
          this.logger.warn(
            `Geoapify route unavailable (HTTP ${response.status})`,
          );
        }
        return null;
      }
      const payload: unknown = await response.json();
      const result = geoapifyApiKey
        ? parseGeoapifyRoute(payload)
        : parseOsrmRoute(payload);
      if (!result) return null;
      void this.cache?.set(cacheKey, result, ROUTE_CACHE_TTL_SECONDS);
      return result;
    } catch (error: unknown) {
      // Geoapify request errors may include the URL, which contains the key.
      this.logger.warn(
        geoapifyApiKey
          ? 'Geoapify route unavailable'
          : `OSRM route unavailable: ${error instanceof Error ? error.message : 'unknown error'}`,
      );
      return null;
    }
  }
}

function parseGeoapifyRoute(value: unknown): TrackingRoute | null {
  const payload = value as { type?: string; features?: unknown } | null;
  if (
    payload?.type !== 'FeatureCollection' ||
    !Array.isArray(payload.features)
  ) {
    return null;
  }
  const feature = payload.features[0] as
    | {
        properties?: { distance?: unknown; time?: unknown };
        geometry?: { type?: string; coordinates?: unknown };
      }
    | undefined;
  const distance = feature?.properties?.distance;
  const time = feature?.properties?.time;
  const geometry = feature?.geometry;
  // The two requested waypoints produce one LineString inside the MultiLineString.
  if (
    typeof distance !== 'number' ||
    !Number.isFinite(distance) ||
    distance < 0 ||
    typeof time !== 'number' ||
    !Number.isFinite(time) ||
    time < 0 ||
    geometry?.type !== 'MultiLineString' ||
    !Array.isArray(geometry.coordinates) ||
    geometry.coordinates.length !== 1
  ) {
    return null;
  }
  const coordinates: unknown = geometry.coordinates[0];
  if (!isRouteCoordinates(coordinates)) return null;
  return {
    coordinates,
    distanceMeters: distance,
    durationSeconds: time,
    source: 'geoapify',
  };
}

function isDistanceResponse(value: unknown): value is {
  code: string;
  routes: { distance: number }[];
} {
  if (!value || typeof value !== 'object') return false;
  const payload = value as Record<string, unknown>;
  if (
    payload.code !== 'Ok' ||
    !Array.isArray(payload.routes) ||
    !payload.routes.length
  )
    return false;
  const route = payload.routes[0] as Record<string, unknown>;
  return typeof route.distance === 'number' && Number.isFinite(route.distance);
}

function parseOsrmRoute(value: unknown): TrackingRoute | null {
  if (!value || typeof value !== 'object') return null;
  const payload = value as Record<string, unknown>;
  if (
    payload.code !== 'Ok' ||
    !Array.isArray(payload.routes) ||
    !payload.routes.length
  )
    return null;
  const route = payload.routes[0] as Record<string, unknown> | null;
  const geometry = route?.geometry as Record<string, unknown> | undefined;
  if (
    typeof route?.distance !== 'number' ||
    !Number.isFinite(route.distance) ||
    typeof route.duration !== 'number' ||
    !Number.isFinite(route.duration) ||
    !isRouteCoordinates(geometry?.coordinates)
  ) {
    return null;
  }
  return {
    coordinates: geometry.coordinates,
    distanceMeters: route.distance,
    durationSeconds: route.duration,
  };
}

function isRouteCoordinates(value: unknown): value is [number, number][] {
  return (
    Array.isArray(value) &&
    value.length >= 2 &&
    value.every(
      (point: unknown) =>
        Array.isArray(point) &&
        point.length === 2 &&
        point.every(
          (coordinate) =>
            typeof coordinate === 'number' && Number.isFinite(coordinate),
        ),
    )
  );
}
