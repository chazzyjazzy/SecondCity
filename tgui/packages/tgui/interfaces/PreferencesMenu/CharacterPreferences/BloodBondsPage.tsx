// THIS IS A DARKPACK UI FILE
import { useState } from 'react';
import { useBackend } from 'tgui/backend';
import { Button, NoticeBox, Section, Table } from 'tgui-core/components';

import { ConfirmModal } from '../components/ConfirmModal';
import type { PreferencesMenuData } from '../types';

type BloodBond = PreferencesMenuData['blood_bonds'][number];

function getDuration(bond: BloodBond) {
  if (!bond.saved) return 'This round only';
  if (bond.rounds_left === null) return 'Forever';
  if (bond.rounds_left === 0) return 'Fades next round';
  return `${bond.rounds_left} more round${bond.rounds_left === 1 ? '' : 's'}`;
}

export function BloodBondsPage() {
  const { act, data } = useBackend<PreferencesMenuData>();
  const [cancelling, setCancelling] = useState<BloodBond | null>(null);

  return (
    <Section title="Blood Bonds">
      {cancelling && (
        <ConfirmModal
          title={`Cancel your bond to ${cancelling.other_name}?`}
          body="This removes it for both characters and can't be undone. Admins will be notified."
          onConfirm={() => {
            act('cancel_blood_bond', { key: cancelling.key });
            setCancelling(null);
          }}
          onCancel={() => setCancelling(null)}
        />
      )}
      {data.blood_bonds.length === 0 ? (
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
          {data.blood_bonds.map((bond) => (
            <Table.Row key={bond.key} className="candystripe">
              <Table.Cell py={0.5}>{bond.other_name}</Table.Cell>
              <Table.Cell>{bond.other_role}</Table.Cell>
              <Table.Cell>{bond.level || '-'}</Table.Cell>
              <Table.Cell>{getDuration(bond)}</Table.Cell>
              <Table.Cell collapsing>
                <Button
                  color="bad"
                  icon="link-slash"
                  onClick={() => setCancelling(bond)}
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
