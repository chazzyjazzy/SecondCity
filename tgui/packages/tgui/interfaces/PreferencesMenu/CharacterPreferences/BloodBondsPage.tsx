// THIS IS A DARKPACK UI FILE
import { useState } from 'react';
import { useBackend } from 'tgui/backend';
import {
  Box,
  Button,
  Input,
  NoticeBox,
  Section,
  Stack,
  Table,
} from 'tgui-core/components';

import { ConfirmModal } from '../components/ConfirmModal';
import type { PreferencesMenuData } from '../types';

type BloodBond = PreferencesMenuData['blood_bonds'][number];

function getDuration(bond: BloodBond) {
  if (!bond.saved) return 'This round only';
  if (bond.rounds_left === null) return 'Forever';
  return `${bond.rounds_left} round${bond.rounds_left === 1 ? '' : 's'} apart`;
}

function BloodRelatives() {
  const { act, data } = useBackend<PreferencesMenuData>();
  const [name, setName] = useState('');

  function addRelative(role: 'sire' | 'childe') {
    act('add_blood_relative', { name, role });
    setName('');
  }

  return (
    <Section title="Add Sire or Childer">
      <Box mb={1} color="label">
        Enter the full name of a character. Once you&apos;re both playing in the
        same canon round, they&apos;ll be asked if they agree. If they entered
        your name too, you&apos;ll be added right away.
      </Box>
      <Stack mb={1}>
        <Stack.Item grow>
          <Input
            fluid
            maxLength={42}
            placeholder="Character name"
            value={name}
            onChange={setName}
          />
        </Stack.Item>
        <Stack.Item>
          <Button
            icon="plus"
            disabled={!name.trim() || !data.can_add_sire}
            tooltip={!data.can_add_sire && 'You can only have one sire.'}
            onClick={() => addRelative('sire')}
          >
            Add Sire
          </Button>
        </Stack.Item>
        <Stack.Item>
          <Button
            icon="plus"
            disabled={!name.trim()}
            onClick={() => addRelative('childe')}
          >
            Add Childe
          </Button>
        </Stack.Item>
      </Stack>
      {data.blood_relatives.length > 0 && (
        <Table>
          {data.blood_relatives.map((relative) => (
            <Table.Row key={relative.name} className="candystripe">
              <Table.Cell py={0.5}>{relative.name}</Table.Cell>
              <Table.Cell>
                {relative.role === 'sire' ? 'Sire' : 'Childe'}
              </Table.Cell>
              <Table.Cell>Waiting to meet</Table.Cell>
              <Table.Cell collapsing>
                <Button
                  icon="times"
                  onClick={() =>
                    act('remove_blood_relative', { name: relative.name })
                  }
                >
                  Remove
                </Button>
              </Table.Cell>
            </Table.Row>
          ))}
        </Table>
      )}
    </Section>
  );
}

export function BloodBondsPage() {
  const { act, data } = useBackend<PreferencesMenuData>();
  const [cancelling, setCancelling] = useState<BloodBond | null>(null);

  return (
    <>
      <Section title="Blood Bonds">
        <Box mb={1} color="label">
          Bonds drop a level after enough canon rounds where the thrall plays
          and the regnant doesn&apos;t.
        </Box>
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
              <Table.Cell>Bond</Table.Cell>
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
      {data.character_preferences.misc.splats === 'splat_kindred' && (
        <BloodRelatives />
      )}
    </>
  );
}
