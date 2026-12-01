import unittest

import app/modules/shared_models/link_preview_model

suite "link preview model setUrls":
  test "keeps the given order":
    let model = newLinkPreviewModel()
    model.setUrls(@["a", "b", "c"])
    check model.getLinks() == @["a", "b", "c"]

    model.setUrls(@["c", "a"])
    check model.getLinks() == @["c", "a"]

    model.setUrls(@["b", "c", "a"])
    check model.getLinks() == @["b", "c", "a"]

  test "lists a repeated url once":
    let model = newLinkPreviewModel()
    model.setUrls(@["a", "a"])
    check model.getLinks() == @["a"]

  # A repeated url followed by another one used to leave an empty item in the
  # model, which crashed on the next access.
  test "a repeated url followed by another one":
    let model = newLinkPreviewModel()
    model.setUrls(@["a", "a", "b"])
    check model.getLinks() == @["a", "b"]
    check model.getCount() == 2

    model.setUrls(@["b", "a", "b", "c", "a"])
    check model.getLinks() == @["b", "a", "c"]
