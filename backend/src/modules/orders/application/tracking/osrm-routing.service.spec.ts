import { OsrmRoutingService } from './osrm-routing.service';

describe('OsrmRoutingService', () => {
  const originalUrl = process.env.OSRM_URL;
  const originalGeoapifyKey = process.env.GEOAPIFY_API_KEY;
  const originalFetch = global.fetch;
  const origin = { latitude: 21.02, longitude: 105.85 };
  const destination = { latitude: 21.03, longitude: 105.86 };
  const service = new OsrmRoutingService();

  beforeEach(() => {
    delete process.env.GEOAPIFY_API_KEY;
  });

  afterEach(() => {
    if (originalUrl === undefined) delete process.env.OSRM_URL;
    else process.env.OSRM_URL = originalUrl;
    if (originalGeoapifyKey === undefined) delete process.env.GEOAPIFY_API_KEY;
    else process.env.GEOAPIFY_API_KEY = originalGeoapifyKey;
    global.fetch = originalFetch;
  });

  it('does not call a public routing service when OSRM is not configured', async () => {
    delete process.env.OSRM_URL;
    global.fetch = jest.fn();
    expect(await service.getRoute(origin, destination)).toBeNull();
    expect(global.fetch).not.toHaveBeenCalled();
  });

  it('returns a real street route using OSRM GeoJSON geometry', async () => {
    process.env.OSRM_URL = 'http://osrm:5000';
    global.fetch = jest.fn().mockResolvedValue({
      ok: true,
      json: () =>
        Promise.resolve({
          code: 'Ok',
          routes: [
            {
              distance: 1700,
              duration: 360,
              geometry: {
                coordinates: [
                  [105.85, 21.02],
                  [105.855, 21.025],
                  [105.86, 21.03],
                ],
              },
            },
          ],
        }),
    });

    const route = await service.getRoute(origin, destination);
    expect(route).toMatchObject({ distanceMeters: 1700, durationSeconds: 360 });
    expect(route?.coordinates).toHaveLength(3);
    const [url, options] = (global.fetch as jest.Mock).mock.calls[0] as [
      string,
      RequestInit,
    ];
    expect(url).toContain(
      '/route/v1/driving/105.85,21.02;105.86,21.03?overview=full&geometries=geojson',
    );
    expect(options.signal).toBeInstanceOf(AbortSignal);
  });

  it('fails closed on a malformed route response', async () => {
    process.env.OSRM_URL = 'http://osrm:5000';
    global.fetch = jest.fn().mockResolvedValue({
      ok: true,
      json: () =>
        Promise.resolve({
          code: 'Ok',
          routes: [{ distance: 100, geometry: { coordinates: [] } }],
        }),
    });
    expect(await service.getRoute(origin, destination)).toBeNull();
  });

  it('uses Geoapify for tracking when its API key is configured', async () => {
    process.env.OSRM_URL = 'http://osrm:5000';
    process.env.GEOAPIFY_API_KEY = 'test-key';
    const coordinates = [
      [105.85, 21.02],
      [105.86, 21.03],
    ];
    const fetchMock = jest.fn().mockResolvedValue({
      ok: true,
      json: () =>
        Promise.resolve({
          type: 'FeatureCollection',
          features: [
            {
              properties: { distance: 1700, time: 360 },
              geometry: { type: 'MultiLineString', coordinates: [coordinates] },
            },
          ],
        }),
    });
    global.fetch = fetchMock;

    await expect(service.getRoute(origin, destination)).resolves.toEqual({
      coordinates,
      distanceMeters: 1700,
      durationSeconds: 360,
      source: 'geoapify',
    });
    const [request] = fetchMock.mock.calls[0] as [string];
    const url = new URL(request);
    expect(url.origin + url.pathname).toBe(
      'https://api.geoapify.com/v1/routing',
    );
    expect(url.searchParams.get('waypoints')).toBe('21.02,105.85|21.03,105.86');
    expect(url.searchParams.get('apiKey')).toBe('test-key');
    expect(url.searchParams.get('units')).toBe('metric');
  });

  it('returns no route when Geoapify refuses a request', async () => {
    process.env.GEOAPIFY_API_KEY = 'test-key';
    global.fetch = jest.fn().mockResolvedValue({ ok: false, status: 429 });

    await expect(service.getRoute(origin, destination)).resolves.toBeNull();
  });
});
