import assert from 'node:assert/strict'
import test from 'node:test'
import { isAdminRoute, isPublicLegalRoute, ROUTES } from '../src/app/routes.ts'

test('routes only admin paths to the internal application', () => {
  assert.equal(isAdminRoute('/admin'), true)
  assert.equal(isAdminRoute('/admin/accounts'), true)
  assert.equal(isAdminRoute('/admin/login'), true)
  assert.equal(isAdminRoute('/'), false)
  assert.equal(isAdminRoute('/privacy'), false)
  assert.equal(isAdminRoute('/terms'), false)
  assert.equal(isAdminRoute('/administrator'), false)
})

test('identifies public legal routes accurately', () => {
  assert.equal(isPublicLegalRoute(ROUTES.PUBLIC.PRIVACY), true)
  assert.equal(isPublicLegalRoute(ROUTES.PUBLIC.TERMS), true)
  assert.equal(isPublicLegalRoute(ROUTES.PUBLIC.HOME), false)
  assert.equal(isPublicLegalRoute(ROUTES.ADMIN.DASHBOARD), false)
})
