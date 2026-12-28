// THIS IS A DARKPACK UI FILE
import { useState } from 'react';
import { useBackend } from 'tgui/backend';
import { Button, NoticeBox, Section, Table } from 'tgui-core/components';

import { ConfirmModal } from '../components/ConfirmModal';
import type { PreferencesMenuData } from '../types';

type BloodTie = PreferencesMenuData['blood_ties'][number];

function getDuration(tie: BloodTie) {
  if (!tie.saved) return 'This round only';
  if (tie.rounds_left === null) return 'Forever';
  if (tie.rounds_left === 0) return 'Fades next round';
  return `${tie.rounds_left} more round${tie.rounds_left === 1 ? '' : 's'}`;
}

export function BloodBondsPage() {
  const { act, data } = useBackend<PreferencesMenuData>();
  const [cancelling, setCancelling] = useState<BloodTie | null>(null);

  return (
    <Section title="Blood Bonds">
      {cancelling && (
        <ConfirmModal
          title={`Cancel your tie to ${cancelling.other_name}?`}
          body="This removes it for both characters and can't be undone. Admins will be notified."
          onConfirm={() => {
            act('cancel_blood_tie', { key: cancelling.key });
            setCancelling(null);
          }}
          onCancel={() => setCancelling(null)}
        />
      )}
      {data.blood_ties.length === 0 ? (
        <NoticeBox info>
          This character has no sire, childer or blood bonds.
        </NoticeBox>
      ) : (
        <Table>
          <Table.Row header>
            <Table.Cell>Name</Table.Cell>
            <Table.Cell>They are your</Table.Cell>
            <Table.Cell>Level</Table.Cell>
            <Table.Cell>Lasts</Table.Cell>
            <Table.Cell collapsing />
          </Table.Row>
          {data.blood_ties.map((tie) => (
            <Table.Row key={tie.key} className="candystripe">
              <Table.Cell py={0.5}>{tie.other_name}</Table.Cell>
              <Table.Cell>{tie.other_role}</Table.Cell>
              <Table.Cell>{tie.level || '-'}</Table.Cell>
              <Table.Cell>{getDuration(tie)}</Table.Cell>
              <Table.Cell collapsing>
                <Button
                  color="bad"
                  icon="link-slash"
                  onClick={() => setCancelling(tie)}
                >
                  Cancel
                </Button>
              </Table.Cell>
            </Table.Row>
          ))}
        </Table>
      )}
    </Section>
  );
}
