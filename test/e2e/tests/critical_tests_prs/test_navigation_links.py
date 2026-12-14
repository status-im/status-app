"""Navigation links that open places in the running app."""
import allure
import pytest

from constants.deep_links import DESTINATIONS
from gui.components.activity_center import ActivityCenter
from gui.elements.object import QObject
from gui.objects_map import activity_center_names
from helpers.deep_link_helper import open_link

pytestmark = [
    pytest.mark.deep_links,
    allure.feature('Deep links'),
]


@allure.title('Navigation links open their destinations')
@allure.description('Each navigation link is handed to the running app and its screen appears.')
@pytest.mark.critical
def test_navigation_links_open_their_destinations(aut, main_screen):
    failures = []
    for link, destination in DESTINATIONS:
        with allure.step(f'{link} opens its destination'):
            open_link(aut, link)
            try:
                QObject(destination).wait_until_appears()
            except TimeoutError as err:
                failures.append(f'{link}: {err}')
                continue
            if destination is activity_center_names.activityCenterPanel:
                # it stays open across links, which would let the next one pass for nothing
                ActivityCenter().close().wait_until_hidden()

    assert not failures, '\n'.join(failures)
