import assert from 'node:assert/strict'
import test from 'node:test'
import { publicApiGet, PublicApiError } from '../src/lib/public-api-client.ts'
import { setAdminAccessToken } from '../src/lib/api-client.ts'
import {
  FALLBACK_CATEGORIES,
  FALLBACK_SERVICES,
  filterPublicServices,
} from '../src/features/landing/data/fallback-catalog.ts'

test('publicApiGet never attaches admin Authorization header or credentials', async () => {
  const originalFetch = globalThis.fetch
  let capturedHeaders: Headers | undefined
  let capturedCredentials: RequestCredentials | undefined

  setAdminAccessToken('secret-admin-token')

  globalThis.fetch = async (_input: RequestInfo | URL, init?: RequestInit) => {
    capturedHeaders = new Headers(init?.headers)
    capturedCredentials = init?.credentials
    return new Response(JSON.stringify({ success: true, data: [] }), {
      status: 200,
      headers: { 'Content-Type': 'application/json' },
    })
  }

  try {
    const res = await publicApiGet<{ success: boolean; data: unknown[] }>('/categories')
    assert.equal(res.success, true)
    assert.equal(capturedHeaders?.get('Authorization'), null)
    assert.equal(capturedCredentials, undefined)
  } finally {
    setAdminAccessToken(null)
    globalThis.fetch = originalFetch
  }
})

test('publicApiGet throws PublicApiError on non-2xx responses without triggering admin refresh', async () => {
  const originalFetch = globalThis.fetch
  let callCount = 0

  globalThis.fetch = async () => {
    callCount++
    return new Response(JSON.stringify({ message: 'Unavailable' }), {
      status: 503,
      headers: { 'Content-Type': 'application/json' },
    })
  }

  try {
    await assert.rejects(
      async () => {
        await publicApiGet('/services')
      },
      (err: Error) => {
        assert.ok(err instanceof PublicApiError)
        assert.equal(err.status, 503)
        return true
      },
    )
    assert.equal(callCount, 1)
  } finally {
    globalThis.fetch = originalFetch
  }
})

test('fallback catalog provides 8 core categories and filters services by category and audience', () => {
  assert.equal(FALLBACK_CATEGORIES.length, 8)
  assert.ok(FALLBACK_SERVICES.length >= 8)

  const hairServices = filterPublicServices(FALLBACK_SERVICES, {
    categorySlug: 'cat-tao-kieu-toc',
  })
  assert.ok(hairServices.length >= 2)
  assert.ok(hairServices.every((s) => s.category.slug === 'cat-tao-kieu-toc'))

  const maleServices = filterPublicServices(FALLBACK_SERVICES, {
    audience: 'MALE',
  })
  assert.ok(maleServices.length > 0)
  assert.ok(
    maleServices.every(
      (s) => s.targetAudience === 'ALL' || s.targetAudience === 'MALE',
    ),
  )
})
