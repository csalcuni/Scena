'use strict';

/** Liste personali. */

const { currentUser } = require('../auth/current');
const { notFound } = require('../errors');
const { readJson, sendJson, sendNoContent } = require('../http/respond');
const v = require('../http/validate');
const lists = require('../repositories/lists');

async function getAll({ request, response }) {
  const user = await currentUser(request);
  sendJson(response, 200, { lists: await lists.all(user.id) });
}

async function create({ request, response }) {
  const user = await currentUser(request);
  const body = await readJson(request);
  const name = v.requiredString(body, 'name', { maxLength: 60 });
  sendJson(response, 201, { list: await lists.create(user.id, name) });
}

async function rename({ request, response, params }) {
  const user = await currentUser(request);
  const listId = v.uuid(params.id, 'id');
  const body = await readJson(request);
  const name = v.requiredString(body, 'name', { maxLength: 60 });

  const list = await lists.rename(user.id, listId, name);
  if (!list) throw notFound('Lista non trovata.');
  sendJson(response, 200, { list });
}

async function remove({ request, response, params }) {
  const user = await currentUser(request);
  const listId = v.uuid(params.id, 'id');

  const deleted = await lists.remove(user.id, listId);
  if (!deleted) throw notFound('Lista non trovata.');
  sendNoContent(response);
}

module.exports = { create, getAll, remove, rename };
